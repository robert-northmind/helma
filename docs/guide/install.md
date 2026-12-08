# Installing Helma

You write a ready-made image to a microSD card, put the card into the case and switch on. It takes about fifteen minutes and no terminal.

## What you need

- the assembled case with the Pi in it ([assembly](assembly.md)),
- a computer with a microSD reader and [Raspberry Pi Imager](https://www.raspberrypi.com/software/),
- a microSD card of 16 GB or more. Everything on it is erased.

## 1. Download the image

From the [latest release](https://github.com/robert-northmind/helma/releases/latest), download the file that ends in `.img.xz` (about 1 GB). Leave it packed: Imager reads it as it is.

## 2. Write the card

Open Raspberry Pi Imager.

**Device:** Raspberry Pi Zero 2 W.

![Imager's list of devices with Raspberry Pi Zero 2 W](../images/install/imager-1-device.png)

**OS:** scroll to the end of the list, choose **Use custom** and pick the file you downloaded.

![The end of Imager's list of systems, with Use custom](../images/install/imager-2-use-custom.png)

**Storage:** your card.

![Imager's list of storage devices with one SD card](../images/install/imager-3-storage.png)

Imager leaves out its Customisation step for this image. Helma asks for the language, Wi-Fi and the rest on its own screen. Choose **Write** and wait until Imager says it is done.

![Imager's summary before writing](../images/install/imager-4-write.png)

## 3. First start

1. The **SAFE SHUTDOWN** switch must be **on**. You set it in [assembly](assembly.md) step 8; if you aren't sure, pull the cartridge out and look in the bay behind it.
2. With the case off, fold the rubber cover at the side of the cartridge aside, push the card in with its gold contacts toward the back of the case, and fold the cover back. The cartridge stays in the case ([picture](assembly.md#where-the-card-goes)).
3. Connect the charger if the battery is new or has been lying empty, and switch the case on.

The Helma picture shows after about 10 seconds and the Welcome screen after about a minute. The first start takes a little longer than later ones: Helma spreads the room for your library over the whole card.

## 4. Welcome

Helma asks five things, once. A goes on, B goes back.

1. **Language**: English, Swedish or German.
2. **Look**: left and right change it. Kids can change it later under Settings.
3. **Parent PIN**: four digits that open Parent mode. Up and down change a digit.
4. **Wi-Fi**: pick your network, then type its password on your phone. Helma has no keyboard, so it opens a small Wi-Fi of its own for this and shows two QR codes one after the other: the first connects the phone to Helma, the second opens the page for the password. Y leaves Wi-Fi for later. Helma needs a 2.4 GHz network.
5. **Time zone**: pick a city that has your time. With Wi-Fi, Helma starts on a guess.

Then the home screen shows, with empty shelves. Next: [first steps](first-steps.md), which starts with adding stories and music.

## Updates

Settings → Parent mode → Software update looks for a newer signed release when you open it and installs it when you say so. If a new version doesn't start properly, Helma goes back to the one before. How releases are made and checked: [releases.md](../releases.md).

Updates bring new versions of Helma. They don't change the operating system underneath; a release that needs that says so, and the way to get it is to write a newer image. Your library is on the card, so copy what you want to keep first.

## SSH, if you want it

The image has no password and SSH is off. To switch it on, put your public key on the card: after writing, take the card out and put it back in, and copy your key to the `bootfs` volume under the name `helma-authorized_keys`.

```sh
cp ~/.ssh/id_ed25519.pub /Volumes/bootfs/helma-authorized_keys     # macOS
```

Then `ssh helma@helma.local`. The user `helma` may use `sudo`. Removing the file switches SSH off again.

## If something goes wrong

| What you see | Likely cause |
|---|---|
| Dark screen after two minutes | The card wasn't written completely, or isn't pushed in all the way. Write it again and let Imager finish its check. On a newly built case, also see the [assembly's table](assembly.md#if-something-is-wrong-later) |
| The case turns off shortly after starting | The battery is flat: connect the charger. Or the card in it isn't a Helma card |
| The power stays on after switching off | SAFE SHUTDOWN is off. Switch it on |
| Your Wi-Fi isn't in the list | It is 5 GHz only. The Pi Zero 2 W needs 2.4 GHz |
| The clock is an hour or more off | Settings → Parent mode → Time zone |

Changing Helma, or building it all yourself: [installing from source](install-from-source.md).
