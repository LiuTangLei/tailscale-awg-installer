# IPv4 only. Import once after checking the exit. This script does NOT enable clients.
# Preconditions: the isolated lab veth/firewall described in README and no FastTrack for these clients.
{
    :local lan "192.168.3.0/24"
    :local router "192.168.3.1"
    :local br "bridge"
    # The release wizard passes the detected LAN and bridge as arguments.
    :if ([:len [:tostr $1]]>0) do={:set lan $1; :set router $2; :set br $3}
    :local ve "tsawg-veth"
    :local inGuard [/ip/firewall/filter/find where comment="TSRAM inbound guard"]
    :local outGuard [/ip/firewall/filter/find where comment="TSRAM outbound guard"]
    :local before [:pick [/ip/firewall/mangle/find where dynamic=no and chain=prerouting] 0]
    :local natFirst [:pick [/ip/firewall/nat/find where dynamic=no] 0]
    :if ([:len $inGuard]!=1 || [:len $outGuard]!=1) do={:error "Missing or duplicate isolated container guards"}
    :if ([:len $natFirst]=0) do={:error "Expected existing WAN NAT"}
    :if ([:len [/interface/veth/find where name=$ve and running=yes]]!=1) do={:error "The container interface is not running"}
    :if ([:len [/ip/address/find where interface=$br and address=($router . "/24")]]!=1) do={:error "Check the LAN address"}
    :if ([:len [/routing/table/find where name="to-tsram"]]>0 || [:len [/ip/firewall/address-list/find where list~"^TSRAM-"]]>0) do={:error "Already configured or conflicting names"}
    :local anchor ([:len $before]=0)
    :if ($anchor) do={
        :set before [/ip/firewall/mangle/add chain=prerouting action=passthrough disabled=yes comment="TSRAM LAN anchor"]
    }
    /routing/table/add name=to-tsram fib
    /ip/route/add routing-table=to-tsram dst-address=0.0.0.0/0 gateway=172.18.24.2@main distance=1 comment="TSRAM LAN exit"
    /ip/route/add routing-table=to-tsram dst-address=0.0.0.0/0 blackhole distance=254 comment="TSRAM LAN guard"
    :foreach p in={"0.0.0.0/8";"10.0.0.0/8";"100.64.0.0/10";"127.0.0.0/8";"169.254.0.0/16";"172.16.0.0/12";"192.168.0.0/16";"224.0.0.0/4";"240.0.0.0/4"} do={
        /ip/firewall/address-list/add list=TSRAM-local address=$p comment="TSRAM LAN local"
    }
    /ip/firewall/filter/add chain=forward action=accept in-interface=$ve out-interface=$br connection-state=established,related dst-address-list=TSRAM-live comment="TSRAM LAN responses" place-before=$inGuard
    /ip/firewall/filter/add chain=forward action=accept in-interface=$br out-interface=$ve src-address=$lan src-address-list=TSRAM-live dst-address-list=!TSRAM-local connection-state=new,established,related comment="TSRAM LAN requests" place-before=$outGuard
    /ip/firewall/mangle/add chain=forward out-interface=$ve protocol=tcp tcp-flags=syn tcp-mss=1241-65535 src-address-list=TSRAM-live action=change-mss new-mss=1240 passthrough=yes comment="TSRAM LAN MSS out" place-before=$before
    /ip/firewall/mangle/add chain=forward in-interface=$ve protocol=tcp tcp-flags=syn tcp-mss=1241-65535 dst-address-list=TSRAM-live action=change-mss new-mss=1240 passthrough=yes comment="TSRAM LAN MSS in" place-before=$before
    :foreach proto in={"udp";"tcp"} do={
        /ip/firewall/mangle/add chain=prerouting in-interface=$br src-address=$lan src-address-list=TSRAM-live dst-address=$router protocol=$proto dst-port=53 action=mark-routing new-routing-mark=to-tsram passthrough=no comment=("TSRAM LAN DNS " . $proto) place-before=$before
        /ip/firewall/nat/add chain=dstnat in-interface=$br src-address=$lan src-address-list=TSRAM-live dst-address=$router protocol=$proto dst-port=53 action=dst-nat to-addresses=1.1.1.1 comment=("TSRAM LAN DNS " . $proto) place-before=$natFirst
    }
    /ip/firewall/mangle/add chain=prerouting in-interface=$br src-address=$lan src-address-list=TSRAM-live dst-address-type=!local dst-address-list=!TSRAM-local action=mark-routing new-routing-mark=to-tsram passthrough=no comment="TSRAM LAN internet" place-before=$before
    :if ($anchor) do={/ip/firewall/mangle/remove $before}
    :put "LAN rules staged."
}
