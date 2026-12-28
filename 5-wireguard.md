# 5. WireGuard

A private, encrypted network between your VMs. Skip it if you have one VM.

## On each VM

```bash
sudo apt install -y wireguard
wg genkey | sudo tee /etc/wireguard/private.key | wg pubkey | sudo tee /etc/wireguard/public.key
sudo chmod 600 /etc/wireguard/private.key
sudo ufw allow 51820/udp
```

The second command prints the VM's **public** key. Note it down for the other VMs. Show the private key, which never leaves this VM:

```bash
sudo cat /etc/wireguard/private.key
```

Create the settings:

```bash
sudo nano /etc/wireguard/wg0.conf
```

```ini
[Interface]
Address = 10.10.0.1/24
ListenPort = 51820
PrivateKey = PRIVATE_KEY_OF_THIS_VM

[Peer]
PublicKey = PUBLIC_KEY_OF_VM2
Endpoint = PUBLIC_IP_OF_VM2:51820
AllowedIPs = 10.10.0.2/32
PersistentKeepalive = 25
```

- `Address` is different on each VM: `10.10.0.1/24`, `10.10.0.2/24`, `10.10.0.3/24`
- Add one `[Peer]` part for each **other** VM

## Start it, and start it again after every restart

```bash
sudo chmod 600 /etc/wireguard/wg0.conf
sudo systemctl enable --now wg-quick@wg0
```

## Try again if it fails

```bash
sudo mkdir -p /etc/systemd/system/wg-quick@wg0.service.d
printf '[Service]\nRestart=on-failure\nRestartSec=5\n' | sudo tee /etc/systemd/system/wg-quick@wg0.service.d/restart.conf
sudo systemctl daemon-reload
```

WireGuard runs inside Linux itself, so there is no program that can crash. What can fail is its start, for example when the network is not ready yet. Then it tries again every 5 seconds.

## Check

```bash
sudo wg show
ping -c 3 10.10.0.2
```

## Let the other VMs use a port

For example PostgreSQL, only through the private network:

```bash
sudo ufw allow in on wg0 to any port 5432 proto tcp
```

After changing `wg0.conf`, run `sudo systemctl restart wg-quick@wg0`.
