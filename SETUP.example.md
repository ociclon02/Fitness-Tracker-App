# Getting it on your phone

Everything on the laptop should already be running (`hub/install-services.sh`).
Copy this file to `SETUP.md` and fill in your own values — that copy is gitignored,
because it ends up holding your hub token.

## 1. Install the app

Phone and laptop on the same WiFi. In your phone's browser:

    http://<your-laptop-hostname>.local:8787/app.apk

**Use the hostname, not an IP.** The laptop's IP changes whenever it joins a different
network, and can change at home too when the DHCP lease renews. The `.local` name is
published by the machine itself over mDNS, so it follows the laptop anywhere.

Find your hostname with `hostname`. If `.local` does not resolve — some networks,
particularly university and corporate WiFi, block mDNS and device-to-device traffic
entirely — fall back to the IP:

    hostname -I | awk '{print $1}'

Android will ask you to allow installs from your browser. It is your own app, signed
with a debug key, so the warning is expected.

## 2. Point it at the laptop

Open **Fitness**. It goes straight to Settings on first run.

| Field | Value |
|---|---|
| Address | `http://<your-laptop-hostname>.local:8787` |
| Token | print it with `cat hub/.secret` |

The token is generated on the hub's first run and stored in `hub/.secret`, which is
gitignored. Never commit it. If it leaks, delete the file and restart the hub — a new
one is generated and the old one stops working immediately.

Tap **Test connection**. You want "Connected. The hub is reachable."

## 3. Set your targets

Below the hub settings. Leave a field blank and its ring shows a running total with no
goal.

## 4. Use it

- **Add meal** opens the camera immediately. Photograph the food, and the packaging too
  if there is any — that is how the food library gets built.
- Say what it is. A weight you state is used exactly, never second-guessed.
- Save. The estimate comes back within about ten minutes of the laptop being awake.
  Review it, adjust any weight, confirm. **Nothing counts until you confirm it.**

## Away from home

The hub runs on your laptop, so the app reaches it only when both are on the same
network. That is the price of nothing leaving your own devices, and it matters less than
it sounds: meals are saved on the phone the instant you hit Save, queue up, and send
themselves when the hub is reachable again. You never lose a meal by being out.

| Situation | Works? |
|---|---|
| Home WiFi | Yes |
| Away, laptop with you on the same WiFi | Usually — but many public, café and university networks isolate clients, and then it will not |
| Laptop tethered to your phone's hotspot | Yes, and this is the most reliable option away from home |
| Phone on mobile data, laptop at home | No. A private address is not reachable from the internet |

## If the laptop reboots

The hub and timers are systemd user services and come back on login. They stop when you
log out of the desktop unless lingering is enabled:

    sudo loginctl enable-linger $USER

## Useful commands

    systemctl --user status fitness-hub        # is the hub up?
    systemctl --user list-timers 'fitness-*'   # when does the pipeline next run?
    ./run-now.sh                               # process the queue right now
    tail -f data/pipeline.log                  # what the pipeline did
    .venv/bin/pytest tests/ -q                 # hub tests
    cd app && flutter test                     # app tests
