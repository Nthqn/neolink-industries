sudo cp /etc/kea/kea-dhcp4.conf /etc/kea/kea-dhcp4.conf.bak-$(date +%F)
sudo tee /etc/kea/kea-dhcp4.conf > /dev/null <<'EOF'
{
"Dhcp4": {
  "interfaces-config": { "interfaces": [ "ens33" ], "dhcp-socket-type": "udp" },
  "lease-database": { "type": "memfile", "persist": true, "lfc-interval": 3600 },
  "valid-lifetime": 28800, "renew-timer": 14400, "rebind-timer": 25200,
  "authoritative": true,
  "multi-threading": { "enable-multi-threading": true, "thread-pool-size": 4, "packet-queue-size": 64 },
  "option-data": [
    { "name": "domain-name-servers", "data": "10.1.10.1, 10.1.10.2" },
    { "name": "domain-name", "data": "neolink.internal" },
    { "name": "domain-search", "data": "neolink.internal" }
  ],
  "hooks-libraries": [
    { "library": "/usr/lib/x86_64-linux-gnu/kea/hooks/libdhcp_lease_cmds.so" },
    { "library": "/usr/lib/x86_64-linux-gnu/kea/hooks/libdhcp_ha.so",
      "parameters": { "high-availability": [ {
        "this-server-name": "srv-dhcp-01",
        "mode": "load-balancing",
        "heartbeat-delay": 10000, "max-response-delay": 60000,
        "max-ack-delay": 5000, "max-unacked-clients": 0, "sync-timeout": 60000,
        "multi-threading": { "enable-multi-threading": true, "http-dedicated-listener": true, "http-listener-threads": 0, "http-client-threads": 0 },
        "peers": [
          { "name": "srv-dhcp-01", "url": "http://10.1.10.20:8000/", "role": "primary", "auto-failover": true },
          { "name": "srv-dhcp-02", "url": "http://10.1.10.21:8000/", "role": "secondary", "auto-failover": true }
        ]
      } ] }
    }
  ],
  "subnet4": [
    {"id": 20, "subnet": "10.1.20.0/24", "user-context": {"vlan": "Direction"}, "option-data": [{"name": "routers", "data": "10.1.20.254"}], "pools": [{"pool": "10.1.20.10 - 10.1.20.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.20.106 - 10.1.20.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 30, "subnet": "10.1.30.0/24", "user-context": {"vlan": "RH"}, "option-data": [{"name": "routers", "data": "10.1.30.254"}], "pools": [{"pool": "10.1.30.10 - 10.1.30.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.30.106 - 10.1.30.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 40, "subnet": "10.1.40.0/24", "user-context": {"vlan": "Compta"}, "option-data": [{"name": "routers", "data": "10.1.40.254"}], "pools": [{"pool": "10.1.40.10 - 10.1.40.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.40.106 - 10.1.40.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 50, "subnet": "10.1.50.0/24", "user-context": {"vlan": "Commerce"}, "option-data": [{"name": "routers", "data": "10.1.50.254"}], "pools": [{"pool": "10.1.50.10 - 10.1.50.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.50.106 - 10.1.50.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 60, "subnet": "10.1.60.0/24", "user-context": {"vlan": "B-Etudes"}, "option-data": [{"name": "routers", "data": "10.1.60.254"}], "pools": [{"pool": "10.1.60.10 - 10.1.60.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.60.106 - 10.1.60.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 70, "subnet": "10.1.70.0/24", "user-context": {"vlan": "S-Tech"}, "option-data": [{"name": "routers", "data": "10.1.70.254"}], "pools": [{"pool": "10.1.70.10 - 10.1.70.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.70.106 - 10.1.70.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 90, "subnet": "10.1.90.0/24", "user-context": {"vlan": "IT"}, "option-data": [{"name": "routers", "data": "10.1.90.254"}], "pools": [{"pool": "10.1.90.10 - 10.1.90.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.90.106 - 10.1.90.200", "client-class": "HA_srv-dhcp-02"}]},
    {"id": 160, "subnet": "10.1.160.0/24", "user-context": {"vlan": "Imprimantes"}, "option-data": [{"name": "routers", "data": "10.1.160.254"}], "reservations": []},
    {"id": 170, "subnet": "10.1.170.0/24", "user-context": {"vlan": "WiFi"}, "option-data": [{"name": "routers", "data": "10.1.170.254"}], "pools": [{"pool": "10.1.170.10 - 10.1.170.105", "client-class": "HA_srv-dhcp-01"}, {"pool": "10.1.170.106 - 10.1.170.200", "client-class": "HA_srv-dhcp-02"}], "valid-lifetime": 14400, "renew-timer": 7200, "rebind-timer": 12600}
  ],
  "loggers": [ { "name": "kea-dhcp4", "output-options": [ { "output": "stdout" } ], "severity": "INFO" } ]
}
}
EOF
sudo chown root:_kea /etc/kea/kea-dhcp4.conf && sudo chmod 640 /etc/kea/kea-dhcp4.conf
sudo grep this-server-name /etc/kea/kea-dhcp4.conf
sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf
