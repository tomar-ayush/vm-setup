# 3. Firewall

```bash
sudo apt install -y ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw --force enable
```

Only if this VM serves a website or API:

```bash
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```

The firewall starts by itself after a restart.

## Check

```bash
sudo ufw status verbose
```

## Close a port again

```bash
sudo ufw delete allow 80/tcp
```
