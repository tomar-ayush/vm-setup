# 4. Account for the app

Your app runs as its own user, which cannot log in and has no sudo. If someone breaks into the app, they do not get the whole VM.

```bash
sudo adduser --system --group --home /opt/myapp myapp
sudo chmod 750 /opt/myapp
```

Passwords and keys of the app go in a file only root can open:

```bash
sudo touch /etc/myapp.env
sudo chmod 600 /etc/myapp.env
```

Edit it with `sudo nano /etc/myapp.env`, one `NAME=value` per line.

## Check

```bash
id myapp
```

`sudo` must not be in the list.

## Do something as this user

```bash
sudo -u myapp whoami
```
