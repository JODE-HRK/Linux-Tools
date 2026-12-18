# Linux-Tools

Small, dependable command-line tools for everyday Linux work, especially on research and GPU servers.

- **No dependencies.** Each tool is a single file that needs only Python 3.8+ (already on almost every Linux system).
- **Safe by default.** Anything that deletes or changes files shows what it will do first, asks before acting, and makes backups.
- **Friendly.** Every tool has `--help` with real examples, clear messages, and colour in the terminal (`NO_COLOR=1` turns it off).

## Install

```bash
git clone https://github.com/JODE-HRK/Linux-Tools.git
cd Linux-Tools
./install.sh            # all tools → ~/.local/bin   (with sudo → /usr/local/bin)
./install.sh --link     # symlink instead, so `git pull` updates them
./install.sh gpu bgrun  # only some tools
./install.sh --uninstall
```

Or in one line, without cloning:

```bash
curl -fsSL https://raw.githubusercontent.com/JODE-HRK/Linux-Tools/main/install.sh | bash
```

## The tools

| Tool | What it does |
|---|---|
| [`autorun`](#autorun) | Start programs **at boot** or **on a schedule** (systemd timers, or cron), with a guided setup |
| [`bgrun`](#bgrun) | Run long jobs in the background: they **survive logout / SSH disconnects**, with logs and status |
| [`gpu`](#gpu) | **Who is using which GPU**; pick free GPUs; **wait for free GPUs**, then start your job |
| [`notify`](#notify) | Get a **message on your phone/WeChat/Feishu/Telegram** when a command finishes |
| [`sysinfo`](#sysinfo) | **One-screen overview** of a machine: OS, CPU, memory, disks, GPUs, network, top processes |
| [`portwho`](#portwho) | **What is using a port**, and free it |
| [`netcheck`](#netcheck) | Diagnose **"why is the network / GitHub / pip not working?"** step by step |
| [`mirror`](#mirror) | Switch pip, conda, npm, Hugging Face and Go to **fast mirrors in China**, and back |
| [`diskuse`](#diskuse) | Find **what is filling your disk**: biggest folders, files, file types |
| [`cleanup`](#cleanup) | See and clean **caches and junk** (pip, conda, npm, logs, Docker, …) |
| [`dupes`](#dupes) | Find **duplicate files** and reclaim the space (hard links or delete) |
| [`snapback`](#snapback) | **Time-Machine-style backups** with rsync: full snapshots that share unchanged files |
| [`extract`](#extract) | Unpack **any archive** safely into its own folder; also create archives |
| [`onchange`](#onchange) | **Re-run a command when files change**: tests, builds, LaTeX, dev servers |
| [`usermgr`](#usermgr) | **Web page to manage Linux users**: add people (one or many), passwords, sudo, SSH keys, groups, lock/delete, health check |

They work well together:

```bash
gpu wait -n 2 -- bgrun --notify -- python train.py   # queue a training run for when 2 GPUs free up, get a message when done
autorun add backup --at "daily 02:30" -- snapback ~/papers /mnt/backup/papers --keep-daily 14 --keep-monthly 12
onchange -e tex,bib -- latexmk -pdf paper.tex          # rebuild your paper on every save
```

---

### autorun

Start a program automatically at boot, on a schedule, or keep it running. Uses systemd when available (with logs in the journal), otherwise cron.

```bash
autorun                                            # guided setup: asks what, when, where
autorun add jupyter --restart -- jupyter lab --no-browser          # always running, restarted if it crashes
autorun add backup --at "daily 02:30" --cmd 'rsync -a ~/papers /mnt/backup/'
autorun add sync --every 15m --dir ~/repo -- git pull --ff-only
autorun add vpn --boot --delay 30 -- /opt/vpn/connect.sh            # at boot, 30 s after start-up
autorun list                                       # all jobs, status, next run
autorun logs backup -f    ·   autorun run backup   ·   autorun pause backup   ·   autorun remove backup
```

Schedules: `every 30s / 15m / 2h / 1d`, `hourly`, `daily`, `daily 08:00`, `weekdays 9am`, `weekends 10:30`, `mon,wed,fri 18:00`, cron (`*/5 * * * *`) or any systemd calendar expression. Without sudo, jobs run as you; with sudo they are system-wide (`--as USER` to run as someone else).

### bgrun

Like `nohup`, but you can find your jobs again.

```bash
bgrun -- python train.py --lr 3e-4          # name chosen from the command: "train"
bgrun -n exp1 --notify -- python train.py   # named; sends a message via `notify` when it ends
bgrun ls                                    # running / done ✓ / failed (exit 1) / stopped, with run time
bgrun log exp1 -f                           # follow output; Ctrl+C stops following, not the job
bgrun kill exp1                             # stops the job and everything it started
bgrun restart exp1   ·   bgrun rm exp1   ·   bgrun clean
```

### gpu

For shared NVIDIA servers.

```bash
gpu                                    # each GPU: FREE/BUSY, utilization, memory, temperature, power, and whose processes
gpu watch                              # live view
gpu mine                               # only your processes
export CUDA_VISIBLE_DEVICES=$(gpu free -n 2)
gpu wait -n 4 -- torchrun --nproc_per_node=4 train.py   # starts as soon as 4 GPUs are free
```

A GPU counts as free when it has no processes, ≤ 500 MiB used and ≤ 10 % utilization (change with `--max-mem`, `--max-util`). `wait` requires GPUs to be free on two checks in a row, so it doesn't grab a GPU while someone restarts their job.

### notify

```bash
notify --setup                          # pick a channel; sends a test message
notify -- python train.py               # "✓ finished: python train.py · server1 · 2h13m" (or ✗ failed (exit 1))
notify --tail 20 -- make                # include the last 20 lines of output
notify --pid 12345                      # forgot? notify when an already-running process ends
notify --min-time 300 -- ./build.sh     # only bother me if it took 5+ minutes
notify "backup finished"                # plain message, e.g. at the end of a script
```

Channels: ntfy (free, no account), Telegram, Feishu/Lark, WeCom (企业微信), DingTalk, Bark, PushPlus, ServerChan (WeChat), Slack, Discord, any webhook, plus desktop pop-ups and the terminal bell. Settings live in `~/.config/linux-tools/notify.conf` (or `NOTIFY_*` environment variables).

### sysinfo

```bash
sysinfo                 # host, CPU, memory, disks, GPUs, network, top processes, with usage bars
sysinfo --public-ip     # also show the public IP
sysinfo --json          # for scripts
```

### portwho

```bash
portwho                 # every listening port: process, user, whether it's open to the network or localhost only
portwho 8080            # who is on 8080?
portwho 8000-9000
portwho --kill 8080     # stop it (asks first; --force for SIGKILL)
portwho --free          # print a free port number
```

### netcheck

Checks, in order: network interface → gateway → DNS → internet → clock → the sites developers need (GitHub, PyPI, npm, Docker Hub, Hugging Face, Conda, mirrors), then tells you what to try.

```bash
netcheck
netcheck --host gitlab.mycompany.com
netcheck --quick
```

### mirror

```bash
mirror                  # what pip, conda, npm, Hugging Face and Go currently use
mirror test             # measure which mirror is fastest from here
mirror use tuna         # or: ustc, bfsu, sjtu, aliyun, tencent, huawei, auto
mirror use aliyun --only pip,npm
mirror reset            # back to the official sources (restores your previous conda channels)
```

Only your own config files are changed (`~/.config/pip/pip.conf`, `~/.condarc`, `~/.npmrc`, and an env file for `HF_ENDPOINT`/`GOPROXY`), each backed up first.

### diskuse

```bash
diskuse                       # biggest items in this folder
diskuse ~ -n 30
sudo diskuse / -x             # whole system, staying on one filesystem
diskuse ~ --files --older 180 --min 100M    # big files untouched for half a year
diskuse ~/data --by-type      # totals per extension (.pt, .ckpt, .mp4, …)
```

### cleanup

```bash
cleanup                 # report only: how much each cache/junk item takes
cleanup pip conda npm   # clean those
cleanup --safe          # clean everything marked safe (asks first)
sudo cleanup --safe     # also package caches, old system logs, crash dumps
```

Items that you might regret (Hugging Face models, Docker) are never included in `--safe`; name them explicitly.

### dupes

```bash
dupes ~/Downloads ~/Documents         # duplicate groups, biggest waste first
dupes ~/data --link                   # replace copies with hard links: space used once, every path keeps working
dupes ~/Downloads --delete --keep oldest
dupes ~/photos --min 1M -n            # -n: preview only
```

Files are compared by content (BLAKE2), never by name.

### snapback

```bash
snapback ~/papers /mnt/backup/papers --keep-daily 7 --keep-weekly 4 --keep-monthly 12
snapback ~ /mnt/usb/home --exclude .cache --exclude node_modules --require-mount /mnt/usb
snapback --list /mnt/backup/papers    # snapshots and how much new data each one added
```

Each snapshot (`2026-12-18_023000/`) is a normal folder you can browse and copy from; `latest` points to the newest. Interrupted backups resume on the next run.

### extract

```bash
extract data.tar.gz                   # → data/   (never sprays files into the current folder)
extract a.zip b.7z c.rar -d ~/out
extract -l release.tar.xz             # list only
extract --pack out.tar.zst src/ README.md
```

tar (gz, bz2, xz, zst, lz4), zip/jar/whl, 7z, rar, gz, bz2, xz, zst, deb, rpm, iso. Refuses entries that try to write outside the target folder, and fixes garbled Chinese file names in zips made on Windows.

### onchange

```bash
onchange -- pytest -x
onchange -e tex,bib -- latexmk -pdf paper.tex
onchange -r -e py -- python app.py    # restart a server on change
onchange -e py -- ruff check {}       # {} = the changed file
```

### usermgr

A web page for managing the people on a shared server (lab, GPU box, class machine).

```bash
sudo usermgr                 # start it, then open the link it prints
usermgr list                 # people, admins, who's online, last login
sudo usermgr check           # health check from the terminal (exit code 1 if something needs attention)
```

On the page:
- **Users:** search and filter (people, admins, online, locked), last login, home folder sizes, export to CSV.
- **New user:** suggests a username from the full name, generates a password that is shown once, makes them pick their own at first login, and can set groups, an expiry date for students and visitors, and an SSH key.
- **Add many:** paste `alice`, `bob, Bob Chen`, `carol, Carol Wu, docker` one per line. Everyone gets a password, and you can download the list as a CSV.
- **Per person:** edit name, shell and expiry date; turn sudo on or off; add or remove groups; reset the password; add or remove SSH keys (shows fingerprints, refuses private keys); stop their programs; **lock** (blocks password *and* SSH-key logins, keeps files, can be undone) or **delete** (can save a copy of the home folder first, and won't delete a home that is shared or not theirs).
- **Groups:** create groups, add and remove members, with warnings for groups that are equivalent to root (`docker`, `lxd`, `disk`, …).
- **Health check:** UID-0 accounts other than root, empty passwords, accounts nobody has used in 90+ days, homes that anyone can write to, broken `.ssh` permissions, sudo rules for people who no longer exist, leftover home folders, and more.
- **History:** every change, by whom and when (`/var/log/usermgr.log`; passwords are never logged).

Safe by default:
- It listens on `127.0.0.1` only. The link contains a random key, and every request must carry it.
- From your laptop, tunnel in with `ssh -L 8787:127.0.0.1:8787 you@server`, then open the link.
- It won't touch root or system accounts (`--allow-system` to allow that), or lock or delete the account you started it from.
- Without root, or with `--read-only`, the page is view-only.
- All changes go through `useradd`, `usermod`, `chpasswd` and `gpasswd`, as a sysadmin would do them by hand.

Options: `--port 9000`, `--open`, `--token-file FILE` (keeps the same link across restarts), and `--host 0.0.0.0 --cert c.pem --key k.pem` to serve HTTPS on the network.

---

## Requirements

- Linux with Python 3.8 or newer.
- `usermgr` uses the standard `useradd`/`usermod`/`chpasswd`/`gpasswd` (installed on Debian, Ubuntu, RHEL, Fedora, Arch, …).
- Optional, used when present: `systemd` (autorun), `rsync` (snapback), `nvidia-smi` (gpu), `7z`/`unrar`/`zstd` (extract), `ss` (portwho, falls back to `/proc`).

## Tests

```bash
tests/run.sh
```

Runs every tool in a temporary folder with a temporary `$HOME`, so it never changes your system. `LT_TEST_ROOT=1 tests/run.sh` also tests `usermgr` for real: it creates, changes and deletes a throwaway user. That needs root or passwordless sudo; CI does it. GitHub Actions runs it on every push (Python 3.8 and 3.12).

## License

MIT. See [LICENSE](LICENSE).
