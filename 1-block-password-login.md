# 1. Block password login

**On your computer**, create an SSH key if you do not have one, and copy it to the VM:

```shell
ssh-keygen -t ed25519
ssh-copy-id root@YOUR_VM_IP
```

Log in. It must not ask for the VM's password:

```shell
ssh root@YOUR_VM_IP
```

Now choose A or B.

## A. Block the password for root only

```bash
echo "PermitRootLogin prohibit-password" | sudo tee /etc/ssh/sshd_config.d/00-root.conf
sudo systemctl restart ssh
```

Root needs the key. Other users can still log in with a password, so bots can still guess theirs.

## B. Block passwords for every user (safer)

```bash
echo "PasswordAuthentication no" | sudo tee /etc/ssh/sshd_config.d/00-passwords.conf
sudo systemctl restart ssh
```

## Block addresses that keep failing

```bash
sudo apt update
sudo apt install -y fail2ban
sudo systemctl enable --now fail2ban
```

## Check

```bash
sudo sshd -T | grep -E "permitrootlogin|passwordauthentication"
sudo fail2ban-client status sshd
```

`without-password` means root can only use a key. fail2ban needs a few seconds after its start before it answers. Keep this window open and test the login from a new one.
