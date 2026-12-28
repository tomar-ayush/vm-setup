# 2. Create your sudo user

```bash
sudo adduser username
sudo usermod -aG sudo username
```

Give the user the same SSH key as root:

```bash
sudo cp -r /root/.ssh /home/username/
sudo chown -R username:username /home/username/.ssh
```

**On your computer**, test it in a new terminal. The second command must print `root`:

```shell
ssh username@YOUR_VM_IP
sudo whoami
```

## Close root login

Only do this after the test above worked:

```bash
echo "PermitRootLogin no" | sudo tee /etc/ssh/sshd_config.d/00-root.conf
sudo systemctl restart ssh
```

From now on, log in as `username`.

## Install updates automatically

```bash
sudo apt update
sudo apt upgrade -y
sudo apt install -y unattended-upgrades
echo 'APT::Periodic::Update-Package-Lists "1";' | sudo tee /etc/apt/apt.conf.d/20auto-upgrades
echo 'APT::Periodic::Unattended-Upgrade "1";' | sudo tee -a /etc/apt/apt.conf.d/20auto-upgrades
```

This installs security updates every day.

## Restart automatically when an update needs it

```bash
echo 'Unattended-Upgrade::Automatic-Reboot "true";' | sudo tee /etc/apt/apt.conf.d/52auto-reboot
echo 'Unattended-Upgrade::Automatic-Reboot-Time "04:00";' | sudo tee -a /etc/apt/apt.conf.d/52auto-reboot
```

The VM restarts at 04:00, only on days when an update needs it. Everything on it is offline for a minute or two. See the VM's clock with `timedatectl`, and use a different hour on each VM so they are never all down together.

## Check

```bash
apt-config dump | grep -E "Unattended-Upgrade \"1\"|Automatic-Reboot"
```
