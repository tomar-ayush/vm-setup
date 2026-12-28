# 7. CI/CD

After this, a push to `main` runs your tests on GitHub. If they pass, the new version goes live.

## The deploy command

```bash
sudo nano /usr/local/bin/deploy-myapp
```

```sh
#!/bin/bash
set -e
cd /opt/myapp/code
sudo -u myapp git pull --ff-only
sudo -u myapp npm ci
sudo -u myapp npm run build
systemctl restart myapp
sleep 5
curl -sS -o /dev/null http://127.0.0.1:8000
echo "myapp is live"
```

```bash
sudo chmod 755 /usr/local/bin/deploy-myapp
sudo deploy-myapp
```

## A user that can only deploy

```bash
sudo adduser --disabled-password --gecos "" deploy
echo "deploy ALL=(root) NOPASSWD: /usr/local/bin/deploy-myapp" | sudo tee /etc/sudoers.d/deploy
sudo chmod 440 /etc/sudoers.d/deploy
sudo visudo -c
```

**On your computer**, create a key for GitHub and show its public part:

```shell
ssh-keygen -t ed25519 -N "" -f deploy_key
cat deploy_key.pub
```

**On the VM**, add it with the deploy command in front, all on one line:

```bash
sudo mkdir -p /home/deploy/.ssh
sudo nano /home/deploy/.ssh/authorized_keys
```

```text
restrict,command="sudo /usr/local/bin/deploy-myapp" PUBLIC_DEPLOY_KEY
```

```bash
sudo chown -R deploy:deploy /home/deploy/.ssh
sudo chmod 700 /home/deploy/.ssh
sudo chmod 600 /home/deploy/.ssh/authorized_keys
```

This key can only start the deploy command. It cannot open a shell.

## GitHub

Show the VM's fingerprint line:

```bash
echo "YOUR_VM_IP $(cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)"
```

In your app's repository, open **Settings**, **Secrets and variables**, **Actions**, and add:

| Secret | Value |
|---|---|
| `DEPLOY_KEY` | Everything in the file `deploy_key` on your computer |
| `DEPLOY_HOSTS` | `YOUR_VM_IP`, one per line if you have several VMs |
| `DEPLOY_KNOWN_HOSTS` | The line printed above, one per VM |

Then delete `deploy_key` from your computer.

Copy [deploy.yml](deploy.yml) into your app's repository as `.github/workflows/deploy.yml`, change the test command in it, and push. Watch the **Actions** tab.

If a new version does not work, undo it with `git revert` and push again.
