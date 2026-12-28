# 6. App and nginx

The example is a Node.js app on port 8000. Change the install, build and start commands to those of your app.

## Get the code

```bash
sudo apt install -y git nodejs npm
```

Become the app's user:

```bash
sudo -u myapp bash
cd ~
```

**Private repository only:** create a key and add it on GitHub under your app's repository, **Settings**, **Deploy keys**, without write access:

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub
```

Download and build the app, then go back to your own user:

```bash
git clone git@github.com:you/myapp.git code
cd code
npm ci
npm run build
exit
```

## Run it as a service

```bash
sudo nano /etc/systemd/system/myapp.service
```

```ini
[Unit]
Description=myapp
After=network-online.target
Wants=network-online.target

[Service]
User=myapp
WorkingDirectory=/opt/myapp/code
EnvironmentFile=/etc/myapp.env
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now myapp
```

- `Restart=always` starts the app again 5 seconds after a crash
- `enable` starts it after the VM restarts
- The app should listen on `127.0.0.1`, not `0.0.0.0`

## nginx

```bash
sudo apt install -y nginx
sudo nano /etc/nginx/sites-available/myapp
```

```nginx
server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/myapp /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl enable --now nginx
sudo systemctl reload nginx
```

## Restart nginx after a crash

Ubuntu does not do this for nginx by itself:

```bash
sudo mkdir -p /etc/systemd/system/nginx.service.d
printf '[Service]\nRestart=always\nRestartSec=5\n' | sudo tee /etc/systemd/system/nginx.service.d/restart.conf
sudo systemctl daemon-reload
```

## HTTPS

The domain's DNS A record must point to the VM. The certificate renews itself.

```shell
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d example.com
```

## Check

```bash
systemctl status myapp nginx --no-pager
curl -I http://127.0.0.1:8000
```

Test the restart by crashing both on purpose. After 10 seconds both must say `active`:

```bash
sudo systemctl kill -s KILL myapp nginx
sleep 10
systemctl is-active myapp nginx
```

Read the app's logs with `sudo journalctl -u myapp -f`.
