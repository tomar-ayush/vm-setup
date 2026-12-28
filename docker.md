# Docker

```bash
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
```

Start a container that comes back after a crash and after a restart of the VM:

```shell
sudo docker run -d --name web --restart unless-stopped -p 127.0.0.1:8080:80 nginx
```

**Docker ignores the firewall.** With `-p 8080:80` the port is open to the whole internet, even when `ufw` blocks it. Always write `127.0.0.1:` in front.

Members of the `docker` group have full control of the VM, so do not add your app's account to it.
