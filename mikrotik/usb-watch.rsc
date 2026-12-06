# Import once after the existing LAN trial and the USB client have been verified.
# Match these names and addresses to the real router. A missing disk allows WAN.
{
    :local drive "usb2-part1"
    :local subnet "192.168.3.0/24"
    :if ([:len [:tostr $1]]>0) do={:set drive $1; :set subnet $2}
    :local diskOk ([:len [/disk/find where slot=$drive and mounted=yes and fs="ext4"]]=1)
    :local node [/container/find where name="tsawg-usb" and running=yes and start-on-boot=yes]
    :local temp [/ip/firewall/address-list/find where list="TSRAM-live" and comment="TSRAM LAN enabled" and dynamic=yes]
    :if (!$diskOk || [:len $node]!=1 || [:len $temp]!=1) do={:error "Check the mounted disk, running client and RAM trial"}
    :if ([:tostr [/container/get $node root-dir]]!=("/" . $drive . "/tsawg/root") || [:tostr [/ip/firewall/address-list/get $temp address]]!=$subnet) do={:error "Unexpected USB root or LAN"}
    :if ([:len [/system/scheduler/find where name="tsusb-watch"]]>0 || [:len [/system/script/find where name="tsusb-watch"]]>0 || [:len [/ip/firewall/address-list/find where list="TSRAM-live"]]!=1) do={:error "Conflicting USB policy"}
    :local cut [:find $subnet ".0/24"]
    :if ([:typeof $cut]!="num") do={:error "Expected a /24 LAN"}
    :local prefix [:pick $subnet 0 $cut]
    /ip/firewall/address-list/add list=TSRAM-live address=($prefix . ".1-" . $prefix . ".254") comment="TSUSB LAN enabled"
    /system/script/add name=tsusb-watch comment="Tailscale USB routing" policy=read,write,test source={
        :local rule [/ip/firewall/address-list/find where list="TSRAM-live" and comment="TSUSB LAN enabled"]
        :if ([:len $rule]!=1) do={:error "Check TSUSB LAN entry"}
        :local off [/ip/firewall/address-list/get $rule disabled]
        :local age [/system/resource/get uptime]
        :local rootPath [:tostr [/container/get [find where name="tsawg-usb"] root-dir]]
        :local usb [:pick $rootPath 1 [:find $rootPath "/" 1]]
        :local diskOk ([:len [/disk/find where slot=$usb and mounted=yes and fs="ext4"]]=1)
        :if (!$diskOk) do={
            :if (!$off && $age>30s) do={
                /ip/firewall/address-list/disable $rule
                :log warning "TSUSB: drive absent, LAN and DNS use WAN"
            }
            :return 0
        }
        :if ($off) do={
            /ip/firewall/address-list/enable $rule
            :log info "TSUSB: LAN and DNS via Tailscale"
        }
        :if ($off || ($age>25s && $age<2m)) do={
            :local node [/container/find where name="tsawg-usb" and stopped=yes and start-on-boot=yes]
            :if ([:len $node]=1 && [/file/get ($usb . "/tsawg/state/tailscaled.state") size]>500 && [/file/get ($usb . "/tsawg/bin/tailscaled") size]>1000000) do={/container/start $node}
        }
    }
    /system/script/run tsusb-watch
    /system/scheduler/add name=tsusb-watch start-time=startup interval=10s on-event=tsusb-watch policy=read,write,test comment="Tailscale USB routing"
    /ip/firewall/address-list/remove $temp
}
