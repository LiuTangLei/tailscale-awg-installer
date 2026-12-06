# Revert the dedicated LAN policy. Keep the container and subnet advertisement.
{
    /system/scheduler/remove [find where name="tsusb-watch" and comment="Tailscale USB routing"]
    /system/script/remove [find where name="tsusb-watch" and comment="Tailscale USB routing"]
    /ip/firewall/address-list/remove [find where list="TSRAM-live" and comment="TSUSB LAN enabled"]
    /ip/firewall/address-list/remove [find where list="TSRAM-live" and comment="TSRAM LAN enabled"]
    /ip/firewall/mangle/remove [find where comment~"^TSRAM LAN "]
    /ip/firewall/nat/remove [find where comment~"^TSRAM LAN "]
    /ip/firewall/filter/remove [find where comment~"^TSRAM LAN "]
    /ip/route/remove [find where routing-table="to-tsram" and comment~"^TSRAM LAN "]
    /ip/firewall/address-list/remove [find where list="TSRAM-local" and comment="TSRAM LAN local"]
    /routing/table/remove [find where name="to-tsram"]
}
