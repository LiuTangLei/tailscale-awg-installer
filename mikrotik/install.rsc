# Template for release.py. The release contains both hashes and the shared rules.
{
    :local base "@BASE@"
    :local owner "Tailscale AWG USB wizard v1"
    :local stage do={
# @include lan-stage
    }
    :local undo do={
# @include lan-rollback
    }
    :local persist do={
# @include usb-watch
    }
    :local web do={
# @include webfig
    }
    :local fetchFile do={
        :local urlPath $1
        :local f $2
        :local sizeBytes $3
        :local expected $4
        :if ([:len [/file/find where name=$f]]>0) do={:error ("File exists: " . $f)}
        /tool/fetch url=$urlPath dst-path=$f check-certificate=yes duration=8m as-value
        :if ([/file/get $f size]!=$sizeBytes) do={:error ("Incomplete download: " . $f)}
        :local hashes ""
        :for offsetBytes from=0 to=($sizeBytes - 1) step=32768 do={
            :local block ([/file/read file=$f offset=$offsetBytes chunk-size=32768 as-value]->"data")
            :set hashes ($hashes . [:convert $block transform=sha512 to=raw])
        }
        :if ([:convert $hashes transform=sha512 to=hex]!=$expected) do={:error ("Checksum mismatch: " . $f)}
        :put ("Verified " . $f)
    }
    :local waitStop do={
        :for i from=1 to=120 do={
            :if ([/container/get $1 stopped]) do={:return true}
            :delay 1s
        }
        :error "Container did not reach stopped state. Inspect /container/print."
    }
    :local waitRun do={
        :for i from=1 to=45 do={
            :if ([/container/get $1 running]) do={:return true}
            :delay 1s
        }
        :error "Container not running. Check USB, package, RAM and device mode."
    }
    :local readFile do={
        :local id [/file/find where name=$1]
        :if ([:len $id]=0) do={:return ""}
        :return [:tostr [/file/get $id contents]]
    }
    :local tailIP do={
        :local addr [:toip $1]
        :if ([:typeof $addr]!="ip" || [:tostr $addr]!=$1) do={:error "Use a single Tailscale IPv4 address"}
        :if (!($addr in 100.64.0.0/10)) do={:error "Expected an address in 100.64.0.0/10"}
    }
    :put "Tailscale AWG for RouterOS ARMv7 - USB setup"
    :if ([:pick $base 0 8]!="https://") do={:error "Use the generated release wizard"}
    :if ([/system/resource/get architecture-name]!="arm") do={:error "This build requires 32-bit ARMv7"}
    :if (![/system/device-mode/get container]) do={:error "Enable containers with /system/device-mode/update container=yes and confirm physically, then retry"}
    :local existing [/container/find where name="tsawg-usb"]
    :if ([:len $existing]>0) do={
        :if ([/container/get $existing comment]!=$owner) do={:error "An existing USB installation was left untouched"}
        :if ([/container/get $existing start-on-boot]) do={
            :put "Already installed. No changes made."
            /container/print without-paging proplist=name,interface,memory-current where name="tsawg-usb"
            /ip/firewall/filter/print stats without-paging where comment~"^TSRAM LAN "
            :return 0
        }
    }
    :local disks [/disk/find where mounted=yes and fs="ext4" and slot~"^usb" and mount-read-only=no]
    :if ([:len $disks]=0) do={:error "Mount a writable USB ext4 disk first. Setup never formats disks."}
    :local drive [:tostr [/disk/get [:pick $disks 0] slot]]
    :if ([:len $disks]>1) do={
        :foreach d in=$disks do={:put [:tostr [/disk/get $d slot]]}
        :set drive [/terminal/ask prompt="USB slot: "]
    }
    :local diskId [/disk/find where slot=$drive and mounted=yes and fs="ext4" and mount-read-only=no]
    :if ([:len $diskId]!=1 || !($drive~"^usb[0-9]+(-part[0-9]+)?\$") || [:tostr [/disk/get $diskId mount-point]]!=$drive) do={:error "Check USB slot and mount point"}
    :local path ($drive . "/tsawg")
    :local stateDir ($path . "/state/")
    :local br "bridge"
    :if ([:len [/interface/bridge/find where name=$br and disabled=no]]!=1) do={
        :set br [/terminal/ask prompt="LAN bridge name: "]
    }
    :local lanId [/ip/address/find where interface=$br and disabled=no and dynamic=no]
    :if ([:len [/interface/bridge/find where name=$br and disabled=no]]!=1 || [:len $lanId]!=1) do={:error "Expected one IPv4 address on the LAN bridge"}
    :local addrText [:tostr [/ip/address/get $lanId address]]
    :local lanIP [:toip [:pick $addrText 0 [:find $addrText "/"]]]
    :local net ([:tostr [/ip/address/get $lanId network]] . "/24")
    :if (!($addrText~"/24\$") || !(($lanIP in 192.168.0.0/16) || ($lanIP in 10.0.0.0/8) || ($lanIP in 172.16.0.0/12)) || ($lanIP in 172.18.24.0/24)) do={:error "Expected a private /24 LAN separate from 172.18.24.0/30"}
    :if ([:len [/interface/list/member/find where list="WAN" and disabled=no]]=0 || [:len [/interface/list/member/find where list="WAN" and interface=$br]]>0) do={:error "Check the WAN interface list"}
    :if ([:len [/ip/firewall/nat/find where chain=srcnat and action=masquerade and out-interface-list="WAN" and !disabled]]=0) do={:error "Expected working WAN list masquerade"}
    :local first [:pick [/ip/firewall/filter/find where dynamic=no] 0]
    :if ([:len $first]=0) do={:error "Set up the router firewall first"}
    :local exitIP ""
    :local advertise "no"
    :local admins ""
    :local doRoute "no"
    :local nodeId $existing
    :if ([:len $existing]=0) do={
        :if ([/disk/get $diskId free]<67108864 || [/system/resource/get free-memory]<39845888) do={:error "Need 64 MiB free on USB and 38 MiB free RAM"}
        :if ([:len [/file/find where name=$path]]>0 || [:len [/interface/find where name="tsawg-veth"]]>0 || [:len [/container/mounts/find where list="tsusb-mount"]]>0 || [:len [/container/envs/find where list="tsram-env"]]>0) do={:error "Existing files, veth or settings. Review the manual guide before proceeding."}
        :foreach a in=[/ip/route/find where connect] do={
            :local prefix [/ip/route/get $a dst-address]
            :if ((172.18.24.1 in $prefix) || (172.18.24.2 in $prefix)) do={:error "Veth subnet already in use"}
        }
        :if ([:len [/ip/firewall/filter/find where comment~"^TSRAM "]]>0 || [:len [/ip/route/find where comment~"^TSRAM "]]>0) do={:error "Existing TSRAM rules"}
        :put ("USB " . $drive . ", LAN " . $net . " on " . $br . ". Check all WAN members, including any backup modem.")
        /interface/list/member/print without-paging where list="WAN"
        :set exitIP [/terminal/ask prompt="AWG exit node Tailscale IPv4: "]
        $tailIP $exitIP
        :if ([/terminal/ask prompt="Send public LAN IPv4 and router-bound client DNS via the exit? [y/N] "]="y") do={:set doRoute "yes"}
        :if ([/terminal/ask prompt="Advertise this LAN to your tailnet? Requires approval and ACLs. [y/N] "]="y") do={:set advertise "yes"}
        :set admins [/terminal/ask prompt="WebFig admin Tailscale IPv4s, comma-separated (Enter disables): "]
        :if ([:len $admins]>0) do={
            :local seen ","
            :foreach peer in=[:toarray $admins] do={
                $tailIP [:tostr $peer]
                :if ([:typeof [:find $seen ("," . $peer . ",")]]="num") do={:error "Duplicate admin"}
                :set seen ($seen . $peer . ",")
            }
            :if ($seen!=("," . $admins . ",")) do={:error "Invalid client list"}
            :if ([:len [/ip/service/find where name="www" and port=80 and disabled=no and dynamic=no]]!=1) do={:error "WebFig needs the existing HTTP service on port 80"}
            :put ("WebFig/HTTP over Tailscale on TCP 8080 for " . $admins)
        }
        :put ("Exit " . $exitIP . ", route LAN " . $doRoute . ", advertise " . $advertise . ". Keys stay on the USB drive.")
        :if ($doRoute="yes") do={:put "Tunnel failure blocks public IPv4. An absent drive allows direct WAN and DNS."}
        :if ([/terminal/ask prompt="Type INSTALL to continue: "]!="INSTALL") do={:put "Cancelled. No changes."; :return 0}
    } else={
        :if ([:tostr [/container/get $nodeId root-dir]]!=("/" . $path . "/root") || [:len [/file/find where name=($stateDir . "enroll")]]!=1) do={:error "Check the incomplete installation and disk slot"}
        :local envGet do={:return [:tostr [/container/envs/get [find where list="tsram-env" and key=$1] value]]}
        :if ([$envGet "TS_LAN"]!=$net || [$envGet "TS_BRIDGE"]!=$br) do={:error "LAN changed. Review the existing setup."}
        :set doRoute [$envGet "TS_ROUTE"]
        :set advertise [$envGet "TS_ADVERTISE"]
        :set exitIP [$envGet "TS_EXIT"]
        :set admins [$envGet "TS_ADMINS"]
        :put ("Pending installation on " . $drive . " for exit " . $exitIP . ", route LAN " . $doRoute . ", advertise " . $advertise . ", admins " . $admins)
        :if ([/terminal/ask prompt="Type RESUME to retry sign-in and verification: "]!="RESUME") do={:return 0}
    }
    :if ($doRoute="yes") do={
        :if (![/system/device-mode/get scheduler] || [:len [/routing/table/find where name="to-tsram"]]>0 || [:len [/ip/firewall/address-list/find where list~"^TSRAM-"]]>0 || [:len [/system/scheduler/find where name="tsusb-watch"]]>0 || [:len [/system/script/find where name="tsusb-watch"]]>0) do={:error "Check scheduler and existing LAN policy"}
        :if ([:len [/ip/firewall/mangle/find where comment~"^TSRAM LAN "]]>0 || [:len [/ip/firewall/nat/find where comment~"^TSRAM LAN "]]>0) do={:error "Existing LAN rules"}
    }
    :if ([:len $existing]=0) do={
        :put "Fetching the ARMv7 build to USB"
        :local archive ($drive . "/tsawg-boot.part")
        :local client ($drive . "/tsawg-client.part")
        :if ([:len [/file/find where name=$archive]]>0 || [:len [/file/find where name=$client]]>0) do={:error "Review existing tsawg-*.part files on USB"}
        :onerror problem in={
            $fetchFile ($base . "/boot.tar") $archive @boot.tar:size@ "@boot.tar:digest@"
            $fetchFile ($base . "/tailscaled") $client @tailscaled:size@ "@tailscaled:digest@"
        } do={
            /file/remove [find where name=$archive]
            /file/remove [find where name=$client]
            :error ("Download failed. Check time, DNS, HTTPS and free USB space, then retry. " . $problem)
        }
        :if ([:len [/disk/find where slot=$drive and mounted=yes and fs="ext4"]]!=1) do={:error "USB drive was disconnected"}
        /file/add name=$path type=directory
        /file/add name=($path . "/bin") type=directory
        /file/add name=($path . "/state") type=directory
        /file/set [find where name=$archive] name=($path . "/boot.tar")
        /file/set [find where name=$client] name=($path . "/bin/tailscaled")
        /file/add name=($stateDir . "enroll") type=file contents="pending"
        /interface/veth/add name=tsawg-veth address=172.18.24.2/30 gateway=172.18.24.1 comment="TSRAM veth"
        /ip/address/add interface=tsawg-veth address=172.18.24.1/30 comment="TSRAM gateway"
        /ip/firewall/filter/add chain=input in-interface=tsawg-veth action=drop comment="TSRAM no router access" place-before=$first
        /ip/firewall/filter/add chain=forward in-interface=tsawg-veth out-interface-list=WAN src-address=172.18.24.2 action=accept comment="TSRAM uplink" place-before=$first
        /ip/firewall/filter/add chain=forward out-interface=tsawg-veth dst-address=172.18.24.2 connection-state=established,related action=accept comment="TSRAM replies" place-before=$first
        /ip/firewall/filter/add chain=forward in-interface=tsawg-veth action=drop comment="TSRAM inbound guard" place-before=$first
        /ip/firewall/filter/add chain=forward out-interface=tsawg-veth action=drop comment="TSRAM outbound guard" place-before=$first
        /container/mounts/add list=tsusb-mount src=("/" . $path . "/bin") dst="/opt/ts"
        /container/mounts/add list=tsusb-mount src=("/" . $path . "/state") dst="/var/lib/tailscale"
        /container/envs/add list=tsram-env key=TS_EXIT value=$exitIP
        /container/envs/add list=tsram-env key=TS_LAN value=$net
        /container/envs/add list=tsram-env key=TS_BRIDGE value=$br
        /container/envs/add list=tsram-env key=TS_ROUTE value=$doRoute
        /container/envs/add list=tsram-env key=TS_ADVERTISE value=$advertise
        /container/envs/add list=tsram-env key=TS_ADMINS value=$admins
        /container/envs/add list=tsram-env key=TS_REQUIRE_STATE value="1"
        /container/add name=tsawg-usb file=($path . "/boot.tar") interface=tsawg-veth root-dir=($path . "/root") layer-dir=($path . "/layers") mountlists=tsusb-mount envlists=tsram-env dns=1.1.1.1,9.9.9.9 memory-max=33554432 start-on-boot=no logging=no comment=$owner
        :delay 2s
        :set nodeId [/container/find where name="tsawg-usb" and comment=$owner]
    } else={
        :if ([/container/get $nodeId running]) do={/container/stop $nodeId}
    }
    $waitStop $nodeId
    :foreach f in={"progress";"login.url";"node.ip"} do={
        /file/remove [find where name=($stateDir . $f)]
    }
    /container/start $nodeId
    $waitRun $nodeId
    :local prev ""
    :local link ""
    :local nodeIP ""
    :local ready false
    :local tries 0
    :while (!$ready && $tries<480) do={
        :delay 2s
        :set tries ($tries + 1)
        :local msg [$readFile ($stateDir . "progress")]
        :if ([:pick $msg 0 6]="error ") do={:error ($msg . " Fix the cause and rerun the command.")}
        :if ($msg!=$prev && [:len $msg]>0) do={:put $msg; :set prev $msg}
        :local urlNow [$readFile ($stateDir . "login.url")]
        :if ($urlNow!=$link && [:pick $urlNow 0 30]="https://login.tailscale.com/a/") do={
            :set link $urlNow
            :put ("Open privately to sign in: " . $link)
        }
        :if ([:len $nodeIP]=0) do={
            :set nodeIP [$readFile ($stateDir . "node.ip")]
            :if ([:len $nodeIP]>0) do={$tailIP $nodeIP; :put ("Node " . $nodeIP . ". Check any exit allowlist now.")}
        }
        :if ($msg="ready" && [:len $nodeIP]>0) do={:set ready true}
        :if (![/container/get $nodeId running]) do={:error "Setup stopped. Check the USB and memory, then rerun."}
    }
    :if (!$ready) do={:error "Setup timeout. LAN unchanged. Rerun to resume."}
    # If finalization fails, restore the existing enrollment marker and remove
    # only this attempt's optional rules so RESUME can verify the same identity.
    :onerror setupError in={
        :if ([:len $admins]>0) do={
            /container/envs/add list=tsram-env key=TS_WEBFIG_NODE value=$nodeIP
            /container/envs/add list=tsram-env key=TS_WEBFIG_ADMINS value=$admins
            $web
        }
        /container/stop $nodeId
        $waitStop $nodeId
        :if ([/file/get ($stateDir . "tailscaled.state") size]<500) do={:error "Check the saved Tailscale identity"}
        /file/remove [find where name=($stateDir . "enroll")]
        /container/set $nodeId start-on-boot=yes
        :delay 2s
        :if ([/container/get $nodeId stopped]) do={/container/start $nodeId}
        $waitRun $nodeId
        :delay 5s
        :if (![/container/get $nodeId running]) do={:error "Startup failed. LAN unchanged."}
        :if ($advertise="yes") do={
            /ip/firewall/filter/add chain=forward action=accept in-interface=tsawg-veth out-interface=$br src-address=172.18.24.2 dst-address=$net connection-state=new,established,related comment="TSRAM subnet" place-before=[find where comment="TSRAM inbound guard"]
            :put ("Approve " . $net . " in Tailscale Machines and review ACLs.")
        }
        :if ($doRoute="yes") do={
            $stage $net [:tostr $lanIP] $br
            :delay 1s
            :if ([:len [/ip/route/find where comment="TSRAM LAN exit" and active=yes]]!=1) do={:error "Inactive exit route"}
            /ip/firewall/address-list/add list=TSRAM-live address=$net dynamic=yes comment="TSRAM LAN enabled"
            $persist $drive $net
            :put "LAN policy enabled. Check a new client connection on the exit node."
        }
    } do={
        /container/set $nodeId start-on-boot=no
        :if ($doRoute="yes") do={$undo}
        :if ([/container/get $nodeId running]) do={/container/stop $nodeId}
        $waitStop $nodeId
        /ip/firewall/filter/remove [find where comment="TSRAM subnet" and chain=forward and in-interface=tsawg-veth]
        /ip/firewall/filter/remove [find where comment="TSRAM WebFig" and chain=input and in-interface=tsawg-veth]
        /ip/route/remove [find where comment="TSRAM WebFig" and gateway=172.18.24.2]
        /container/envs/remove [find where list="tsram-env" and key~"^TS_WEBFIG_"]
        :if ([:len [/file/find where name=($stateDir . "enroll")]]=0) do={
            /file/add name=($stateDir . "enroll") type=file contents="pending"
        }
        :error ("Setup incomplete. Optional rules rolled back; node state kept. Rerun and choose RESUME. " . $setupError)
    }
    :if ([:len $admins]>0) do={:put ("WebFig for selected admins: http://" . $nodeIP . ":8080/")}
    :put ("Tailscale AWG installed on " . $drive . ". Run /ctl check in the container shell for diagnostics.")
}
