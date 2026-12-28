# VM setup

Set up a new VM, secure it, run your app on it, and deploy every push automatically.

Made for a fresh **Ubuntu 24.04** VM. Do the steps in this order:

| Step | Script | What it does |
|---|---|---|
| 1 | [1-block-password-logins.sh](scripts/1-block-password-logins.sh) | Stops password guessing: only your SSH key can log in |
| 2 | [2-create-admin-user.sh](scripts/2-create-admin-user.sh) | Creates your own sudo user, then closes root login |
| 3 | [3-firewall.sh](scripts/3-firewall.sh) | Closes every port you do not need |
| 4 | [4-create-app-account.sh](scripts/4-create-app-account.sh) | Creates an account without sudo that only runs your app |
| 5 | [5-wireguard.sh](scripts/5-wireguard.sh) | Connects your VMs over a private, encrypted network |
| 6 | [6-host-app.sh](scripts/6-host-app.sh) | Runs your app behind nginx, with HTTPS |
| 7 | [7-cicd.sh](scripts/7-cicd.sh) and [deploy.yml](deploy.yml) | Tests and deploys every push |
| Check | [check.sh](scripts/check.sh) | Shows what is fine and what is not |
| Optional | [install-docker.sh](scripts/install-docker.sh) | Installs Docker |

## How to run a script

You do not clone this repository. Each script works alone and asks for what it needs.

1. Open the script on GitHub and press the **Copy raw file** button.
2. On the VM, make an empty file and open it: `nano 1.sh`
3. Paste, then save with `Ctrl+O`, `Enter`, and close with `Ctrl+X`.
4. Run it: `sudo bash 1.sh`

Every script can be run again safely.

## Before you start

- **An SSH key on your computer.** Create one with `ssh-keygen -t ed25519`. Show the public part with `cat ~/.ssh/id_ed25519.pub`. Never copy the file without `.pub` anywhere.
- **The console on your provider's website.** Check that it opens. It is your way back in if SSH ever fails.
- **For HTTPS:** a domain whose DNS A record points to the VM.
- If your provider has its own firewall page, open TCP ports 22, 80 and 443 there too.

## Step 1: Block password logins

Bots start guessing passwords minutes after a VM goes online. This step makes guessing useless.

Log in with `ssh root@YOUR_VM_IP` and run `1-block-password-logins.sh`. It asks for your **public** SSH key.

- Passwords no longer work for SSH, for any user
- An address with 5 failed logins in 10 minutes is blocked for an hour
- Updates are installed now, and security updates install themselves from now on

Root can still log in with your key until step 2 is finished. Closing it earlier could lock you out.

**Check:** keep the window open. From a new terminal, `ssh root@YOUR_VM_IP` must log in without asking for the VM's password.

## Step 2: Create your sudo user

Run `2-create-admin-user.sh` as root. It asks for a user name and a password for `sudo`.

It then waits until you log in as that user from a new terminal. Only after it has seen that login does it close root.

**Check:**

```bash
ssh YOUR_USER@YOUR_VM_IP
sudo whoami
```

This prints `root`. `ssh root@YOUR_VM_IP` is now refused. Use your own user from here on.

## Step 3: Firewall

Run `3-firewall.sh`. Everything coming in is blocked except SSH, and ports 80 and 443 if the VM serves a website. Answer `no` on VMs that only do background work.

**Check:** `sudo ufw status`

## Step 4: Account for the app

Run `4-create-app-account.sh`. It asks for a short app name, such as `myapp`.

The new account cannot log in and cannot use sudo. If someone breaks into your app, they do not get the whole VM.

Passwords and keys of the app go in `/etc/myapp.env`, one `NAME=value` per line. Only root can open the file:

```bash
sudo nano /etc/myapp.env
```

## Step 5: WireGuard

Skip this if you have one VM. Use it when a VM needs something on another one, such as a database.

1. Run `5-wireguard.sh` on **each** VM. Give each its own private address: `10.10.0.1`, `10.10.0.2`, `10.10.0.3`. When it asks for another VM's key, press `Enter`.
2. Note the public key each VM prints.
3. Run it again on each VM and add all the **other** VMs: public key, public IP, private address.

If your provider has its own firewall, open UDP port 51820 between the VMs.

**Check:** `ping 10.10.0.2` from the first VM.

To let the other VMs use one port, for example PostgreSQL:

```bash
sudo ufw allow in on wg0 to any port 5432 proto tcp
```

## Step 6: Host your app

Run `6-host-app.sh`. It asks for:

| Question | Example |
|---|---|
| Git address | `git@github.com:you/myapp.git` |
| Branch | `main` |
| Ubuntu packages | `nodejs npm` or `python3-venv` |
| Command that prepares it | `npm ci && npm run build` |
| Command that starts it | `node server.js` |
| Port | `8000` |
| Domain | `app.example.com`, or empty for no HTTPS |

- For a **private repository** it prints a key. Add it on GitHub under your app's repository, **Settings**, **Deploy keys**, without write access.
- The app must listen on `127.0.0.1`, not `0.0.0.0`, so visitors only reach it through nginx.
- The app must answer on its port. A background worker without a port does not fit this script.

It also creates the command `sudo deploy-myapp`, which puts the newest version live. If the new version does not start, the previous one is started again.

**Check:** open your domain, or `http://YOUR_VM_IP`, in a browser.

## Step 7: CI/CD

After this, a push to `main` runs your tests. If they pass, the new version goes live on every VM.

1. Run `7-cicd.sh` on the **first** VM. Press `Enter` when it asks for a deploy key, and it makes one.
2. In your app's repository on GitHub, open **Settings**, **Secrets and variables**, **Actions**, and add the three secrets it prints:

   | Secret | Value |
   |---|---|
   | `DEPLOY_KEY` | The private key, all lines |
   | `DEPLOY_HOSTS` | The VMs' public IP addresses, one per line |
   | `DEPLOY_KNOWN_HOSTS` | The line printed on each VM, one per line |

3. For **more VMs**, run it on each and paste the public deploy key from the first VM. Add each VM's line to `DEPLOY_HOSTS` and `DEPLOY_KNOWN_HOSTS`. They are deployed in that order, and it stops at the first one that fails.
4. Copy [deploy.yml](deploy.yml) into your app's repository as `.github/workflows/deploy.yml`. Change the line under **Tests** to your own test command, and `main` if your branch has another name.
5. Push, and watch the **Actions** tab.

The key in GitHub can do one thing: deploy a commit that is already on your branch. It cannot open a shell on the VM. Anyone who can push to that branch can still change what runs, so protect it under **Settings**, **Branches**.

## Check everything

Run `check.sh`. Every line should start with `ok`.

## Daily commands

| To | Run |
|---|---|
| Put the newest version live by hand | `sudo deploy-myapp` |
| Go back to an older version | `sudo deploy-myapp FULL_COMMIT_ID` |
| See if the app runs | `systemctl status myapp` |
| Read its logs | `sudo journalctl -u myapp -f` |
| Restart it, for example after changing `/etc/myapp.env` | `sudo systemctl restart myapp` |
| See blocked addresses | `sudo fail2ban-client status sshd` |

## Docker

**Docker ignores the firewall.** A port published with `-p 5432:5432` is open to the whole internet, even when `ufw` blocks it. Publish it to the VM only:

```bash
docker run -p 127.0.0.1:5432:5432 postgres:17
```

Members of the `docker` group have full control of the VM, so do not add your app's account to it.

## If something goes wrong

| Problem | What to do |
|---|---|
| You cannot log in | Open the console on your provider's website and run `sudo rm /etc/ssh/sshd_config.d/00-hardening.conf && sudo systemctl try-reload-or-restart ssh` |
| Your own address is blocked | From the console: `sudo fail2ban-client set sshd unbanip YOUR_IP` |
| `502 Bad Gateway` | The app is not running or uses another port: `sudo journalctl -u myapp -n 50` |
| HTTPS fails | Check that the domain points to this VM and that ports 80 and 443 are open at your provider |
| GitHub cannot deploy | Check the three secrets. If the VM was reinstalled, its line in `DEPLOY_KNOWN_HOSTS` changed |

## What this does not do

- **Backups.** Copy your data to another place, and test that you can restore it.
- **Alerts.** Nothing tells you when the app is down.
