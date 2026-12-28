# VM setup

Commands to set up a new **Ubuntu 24.04** VM, secure it, and run your app on it. Do the steps in order.

| Step | What it does |
|---|---|
| [1. Block password login](1-block-password-login.md) | Stops password guessing |
| [2. Create your sudo user](2-create-sudo-user.md) | Your own user, no root login, automatic updates and restarts |
| [3. Firewall](3-firewall.md) | Closes every port you do not need |
| [4. Account for the app](4-app-account.md) | Runs your app without sudo |
| [5. WireGuard](5-wireguard.md) | Private network between your VMs |
| [6. App and nginx](6-app-and-nginx.md) | Runs your app, restarts it after a crash, adds HTTPS |
| [7. CI/CD](7-cicd.md) | Every push is tested and deployed |
| [Docker](docker.md) | Optional |

Replace these names in the commands:

| Name | Put in |
|---|---|
| `YOUR_VM_IP` | The VM's public IP address |
| `username` | The user you will log in as |
| `myapp` | The name of your app |
| `example.com` | Your domain |

If your provider has its own firewall page, open TCP ports 22, 80 and 443 there too.

**Locked out?** Open the console on your provider's website, delete the files that start with `00-` in `/etc/ssh/sshd_config.d/`, and run `systemctl restart ssh`.
