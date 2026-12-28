# VM setup

Scripts to set up a new Linux VM, secure it, and host an application on it.

Made for a fresh **Ubuntu 24.04** VM. Every script can be run again safely.

| Step | Script | What it does |
|---|---|---|
| 1 | `scripts/01-admin-user.sh` | Creates your own user with your SSH key |
| 2 | `scripts/02-secure.sh` | Updates, firewall, SSH with keys only, blocks repeated failed logins |
| 3 | `scripts/03-host-app.sh` | Runs your app as a service behind nginx, with HTTPS |
| 4 | `scripts/check.sh` | Shows what is fine and what is not |
| Optional | `scripts/private-network.sh` | Connects several VMs over an encrypted private network |
| Optional | `scripts/install-docker.sh` | Installs Docker |

## Before you start

You need:

- The VM's IP address and its root login
- An SSH key on your computer. Create one with `ssh-keygen -t ed25519` and show the public part with `cat ~/.ssh/id_ed25519.pub`
- For HTTPS: a domain whose DNS A record points to the VM

If your provider has its own firewall page, open ports 22, 80 and 443 there too.

## 1. Get the scripts and fill in the settings

Log in to the VM as root:

```bash
ssh root@YOUR_VM_IP
apt update && apt install -y git
git clone https://github.com/tomar-ayush/vm-setup.git
cd vm-setup
cp setup.conf.example setup.conf
nano setup.conf
```

For steps 1 and 2 you only need these:

| Setting | Meaning |
|---|---|
| `ADMIN_USER` | The user you will log in as |
| `ADMIN_SSH_KEY` | Your **public** key, the whole line from the `.pub` file |
| `SUDO_PASSWORD` | `yes` asks for a password for admin commands. `no` does not, so anyone with your SSH key has full control |

`setup.conf` is ignored by git, so it is never uploaded.

## 2. Create your user

```bash
bash scripts/01-admin-user.sh
```

**Test it before you go on.** Open a new terminal on your computer:

```bash
ssh YOUR_USER@YOUR_VM_IP
sudo whoami
```

It must print `root`.

## 3. Secure the VM

```bash
bash scripts/02-secure.sh
```

Afterwards:

- Only SSH keys work. Passwords and root logins are refused
- The firewall blocks everything except SSH
- An address with 5 failed logins in 10 minutes is blocked for an hour
- Security updates install themselves

**Keep the old window open** and check that you can still log in from a new one. If you cannot, the script prints the command that undoes it.

From now on, log in as your own user. Move the folder there once:

```bash
sudo mv /root/vm-setup ~/ && sudo chown -R $USER: ~/vm-setup && cd ~/vm-setup
```

## 4. Host your application

Fill in the app settings in `setup.conf`:

| Setting | Meaning | Example |
|---|---|---|
| `APP_NAME` | Short name, small letters | `myapp` |
| `APP_REPO` | Git address | `https://github.com/you/myapp.git` |
| `APP_BRANCH` | Branch to run | `main` |
| `APP_PACKAGES` | Ubuntu packages the app needs | `python3-venv` |
| `APP_BUILD` | Command that prepares the app | `npm ci && npm run build` |
| `APP_START` | Command that starts the app | `node server.js` |
| `APP_PORT` | Port the app listens on | `8000` |
| `DOMAIN` | Your domain. Empty means no HTTPS | `app.example.com` |
| `TLS_EMAIL` | Contact address for the HTTPS certificate | `you@example.com` |

The app should listen on `127.0.0.1`, not `0.0.0.0`, so that visitors only reach it through nginx.

```bash
sudo bash scripts/03-host-app.sh
```

**Private repository:** use the SSH address, `git@github.com:you/myapp.git`. The first run prints a key. Add it to the repository as a read-only deploy key, then run the script again.

**Passwords and keys of your app** go into `/etc/APP_NAME.env`, one `NAME=value` per line. Only root can read the file. Restart the app after a change:

```bash
sudo nano /etc/myapp.env
sudo systemctl restart myapp
```

## 5. Check everything

```bash
sudo bash scripts/check.sh
```

Every line should start with `ok`.

## Daily commands

| To | Run |
|---|---|
| Put a new version live | `sudo bash scripts/03-host-app.sh` |
| See if the app runs | `systemctl status myapp` |
| Read its logs | `journalctl -u myapp -f` |
| Restart it | `sudo systemctl restart myapp` |
| See blocked addresses | `sudo fail2ban-client status sshd` |
| See open ports | `sudo ufw status` |

## Several VMs

Use this when one VM needs something on another, such as a database. The traffic is encrypted, and the database is never open to the internet.

1. On **each** VM, set its own private address in `setup.conf`:

   ```
   WG_ADDRESS=10.10.0.1/24
   ```

   Use `10.10.0.2/24` on the second VM, and so on.
2. Run `sudo bash scripts/private-network.sh` on each VM. It prints that VM's public key.
3. On each VM, list the **other** VMs, one per line:

   ```
   WG_PEERS="PUBLIC_KEY_OF_VM2 PUBLIC_IP_OF_VM2 10.10.0.2
   PUBLIC_KEY_OF_VM3 PUBLIC_IP_OF_VM3 10.10.0.3"
   ```
4. Run the script again on each VM. If your provider has its own firewall, open UDP port 51820 between the VMs.
5. Run `sudo bash scripts/check.sh`. It tests the connection to each VM.

To let the other VMs reach one port, for example PostgreSQL:

```bash
sudo ufw allow in on wg0 to any port 5432 proto tcp
```

## Docker

```bash
sudo bash scripts/install-docker.sh
```

**Docker ignores the firewall.** A port published as `-p 5432:5432` is open to the whole internet, even when `ufw` blocks it. Publish it to the VM only:

```bash
docker run -p 127.0.0.1:5432:5432 postgres:17
```

Do not add users to the `docker` group unless they may have full control of the VM.

## If something goes wrong

| Problem | What to do |
|---|---|
| You cannot log in | Open the VM's console on your provider's website, log in there, and run `rm /etc/ssh/sshd_config.d/00-hardening.conf && systemctl try-reload-or-restart ssh` |
| Your own address is blocked | From the console: `fail2ban-client set sshd unbanip YOUR_IP` |
| The website shows `502 Bad Gateway` | The app is not running or uses another port: `journalctl -u myapp -n 50` |
| HTTPS fails | Check that the domain points to this VM and that ports 80 and 443 are open at your provider |

## What this does not do

- **Backups.** Copy your data to another place, and test that you can restore it
- **Monitoring.** Nothing tells you when the app is down
