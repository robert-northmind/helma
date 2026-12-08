# Installing Helma from source

For changing Helma yourself, or for building everything from this repository. To only use Helma, write the ready-made card image instead: [installing Helma](install.md).

You write Raspberry Pi OS to the card, run one setup script on the Pi over SSH, and install a build of Helma. Allow about an hour, most of it waiting.

## What you need

- the assembled case with the Pi in it ([assembly](assembly.md)), the SAFE SHUTDOWN switch still **off**,
- a Mac or Linux computer with a microSD reader, [Raspberry Pi Imager](https://www.raspberrypi.com/software/), `git` with [Git LFS](https://git-lfs.com), `rsync`, and Docker (to build Helma for the Pi),
- your Wi-Fi's name and password (2.4 GHz).

## 1. Get Helma

```sh
git clone https://github.com/robert-northmind/helma.git
cd helma
```

Git LFS brings the learning games' spoken clips (about 200 MB). Without it the games are silent.

## 2. Write the card

In Raspberry Pi Imager:

1. **Device:** Raspberry Pi Zero 2 W. **OS:** Raspberry Pi OS (other) → **Raspberry Pi OS Lite (64-bit)**. **Storage:** your card.
2. In the settings Imager offers, set a hostname (for example `helma`), a username and password of your own, your Wi-Fi with its country, and enable SSH (a public key is best).
3. Write the card and wait for the check to finish.

Then, **before the card's first start**, with the card still in the computer:

```sh
scripts/prepare_card.sh            # on Linux: scripts/prepare_card.sh <where bootfs is mounted>
```

This stops the first start from spreading the system over the whole card. The setup needs that room for your library.

## 3. First start

Put the card into the slot at the side of the case, connect the charger and switch the case on. The screen stays dark for now: the display isn't set up yet. The first start takes about four minutes.

```sh
ssh <user>@<hostname>.local
```

No answer? Wait a few more minutes, check that the Wi-Fi is 2.4 GHz, and look for the hostname in your router's list of devices.

## 4. Set up the device

Copy the setup files to the Pi and run the setup, from the `helma` folder on the computer:

```sh
rsync -a --relative scripts system config app/assets <user>@<hostname>.local:helma-setup/
ssh -t <user>@<hostname>.local 'cd helma-setup && sudo sh scripts/setup_device.sh && sudo reboot'
```

It takes about 25 minutes, mostly for the system's own updates. It sets up the display, sound and buttons for the case, makes the system read-only (so switching off mid-song can't damage it), and puts a data partition for your library on the rest of the card.

When the Pi has restarted, **switch SAFE SHUTDOWN on**: switch the case off, slide SAFE SHUTDOWN to on, switch the case on again.

## 5. Install Helma

Build Helma for the Pi and send it over, from the `helma` folder:

```sh
scripts/build_release.sh app       # the interface, built in Docker (slow the first time)
scripts/vendor_service.sh          # the service's libraries
scripts/deploy.sh <user>@<hostname>.local
```

Helma starts by itself. From now on it shows its splash about 10 seconds after switching on, and the home screen after about 25.

## The card image

`scripts/build_image.sh` makes the card image from a signed release: it runs the same setup inside a stock Raspberry Pi OS image and installs the release into it. It needs Docker and the release's files in `build/release` (`scripts/make_release.sh`, or downloaded from a release). For published releases a workflow does this and attaches the image ([releases.md](../releases.md#the-card-image)).

## Updates

A device set up like this takes the signed releases published in this repository: Settings → Parent mode → Software update looks for a newer one when you open it, and installs it when you say so. If a new version doesn't start properly, Helma goes back to the one before. How releases are made and checked: [releases.md](../releases.md).

If you change Helma yourself, keep installing your own builds with `scripts/deploy.sh`, or publish your own signed releases from a fork ([releases.md](../releases.md#forks)).

## If something goes wrong

| What you see | Likely cause |
|---|---|
| No SSH after the first start | Wrong Wi-Fi name or password, a 5 GHz-only network, wrong country, or the card wasn't written completely |
| The case turns off shortly after starting | SAFE SHUTDOWN is on before the setup ran. Switch it off, finish step 4, then switch it on |
| The power stays on after switching off | SAFE SHUTDOWN is off. Switch it on |
| Dark screen after step 4 | Wait two minutes, then look at `dmesg \| grep -i -E "dpi\|drm\|panel"` over SSH |
| The learning games don't speak | The clone was made without Git LFS: run `git lfs pull` and deploy again |

Next: [first steps](first-steps.md).
