# Optional. Configure TS_WEBFIG_NODE and TS_WEBFIG_ADMINS in tsram-env first.
# The only reachable management service here is the RouterOS HTTP listener.
{
    :local guard [/ip/firewall/filter/find where comment="TSRAM no router access" and chain=input and action=drop and !disabled]
    :local n [/container/envs/find where list="tsram-env" and key="TS_WEBFIG_NODE"]
    :local a [/container/envs/find where list="tsram-env" and key="TS_WEBFIG_ADMINS"]
    :if ([:len $guard]!=1 || [:len $n]!=1 || [:len $a]!=1) do={:error "Check container settings and input guard"}
    :if ([:tostr [/ip/firewall/filter/get $guard in-interface]]!="tsawg-veth") do={:error "Wrong input guard interface"}
    :if ([:len [/ip/service/find where name="www" and port=80 and disabled=no and dynamic=no]]!=1) do={:error "Expected an existing WWW service on port 80"}
    :if ([:len [/ip/address/find where interface="tsawg-veth" and address="172.18.24.1/30"]]!=1) do={:error "Unexpected veth address"}
    :if ([:len [/ip/firewall/filter/find where comment="TSRAM WebFig"]]>0 || [:len [/ip/route/find where comment="TSRAM WebFig"]]>0) do={:error "Review existing WebFig rules before installing"}
    :local node [:toip [/container/envs/get $n value]]
    :local admins [:toarray [/container/envs/get $a value]]
    :if ([:typeof $node]!="ip" || [:len $admins]=0) do={:error "Missing Tailscale addresses"}
    :if (!($node in 100.64.0.0/10)) do={:error "Expected a Tailscale node IPv4"}
    :local seen ","
    :foreach entry in=$admins do={
        :local peer [:toip $entry]
        :if ([:typeof $peer]!="ip" || [:tostr $peer]!=[:tostr $entry]) do={:error "Expected single IPv4 addresses"}
        :if (!($peer in 100.64.0.0/10) || $peer=$node) do={:error "Expected distinct Tailscale client IPv4 addresses"}
        :if ([:typeof [:find $seen ("," . $peer . ",")]]="num") do={:error "Duplicate client"}
        :set seen ($seen . $peer . ",")
        :if ([:len [/ip/route/find where dst-address=($peer . "/32") and routing-table=main]]>0) do={:error "Client route already exists"}
    }
    :foreach entry in=$admins do={
        :local peer [:toip $entry]
        /ip/route/add dst-address=($peer . "/32") gateway=172.18.24.2 routing-table=main comment="TSRAM WebFig"
        /ip/firewall/filter/add chain=input action=accept in-interface=tsawg-veth src-address=$peer dst-address=172.18.24.1 protocol=tcp dst-port=80 connection-state=new,established place-before=$guard comment="TSRAM WebFig"
    }
}
