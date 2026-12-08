# First steps

## The buttons

| Button | Does |
|---|---|
| D-pad | Moves. Left and right flip through covers; while something plays they change the chapter or song |
| **A** | Opens, plays, pauses |
| **B** | Back |
| **X** | Shows what is playing |
| **Y** | An extra on some screens: says a question again in the learning games, searches again in Wi-Fi |
| Wheel on the side | Volume |

The screen goes dark after two minutes without a press (Settings → Screen timeout). The first press only wakes it.

## Parent mode

Settings → Parent mode asks for the four-digit PIN chosen on the first start. Up and down change a digit, A moves on, B steps back a digit. Behind it: Timer, Manage library, Learn, Wi-Fi, Bluetooth, Max volume, Time zone, Software update and Change PIN. Parent mode locks again when you leave it or the screen sleeps.

A forgotten PIN is reset over SSH ([how to switch SSH on](install.md#ssh-if-you-want-it)):

```sh
cd /opt/gpi/current/service && sudo -u gpi python3 -m gpi_service.parent_pin --data /var/lib/gpi reset
```

## Add stories and music

1. On Helma: Settings → Parent mode → **Manage library**. It shows a QR code, an address and a four-digit code.
2. Scan the QR code with a phone on the same Wi-Fi, or open the address on a computer and type the code.
3. On the page, make a new story or album, give it a title, pick Stories or Music and, if you like, a series. Then add the audio files: MP3, M4A, M4B, AAC, OGG, Opus, FLAC or WAV.
4. Set a cover: upload a picture, or search by title and pick one.

It appears on Helma a couple of seconds later. The same page renames, reorders, moves and deletes. The page closes by itself 15 minutes after you leave the Manage library screen.

Use audio you own or may copy, such as your own CDs and downloads you bought.

## A timer

Parent mode → **Timer**: a length from 5 to 120 minutes, and what happens at the end. *Play a sound* stops playback with a jingle. *Lock Helma* also locks it until you type the PIN. Helma chimes two minutes before the end.

## How loud

Parent mode → **Max volume** has one limit each for the speaker, wired headphones and Bluetooth. The case doesn't tell Helma whether headphones are plugged in, so the first row says which of speaker and headphones is in use.

## Bluetooth headphones

Parent mode → **Bluetooth**: switch it on, put the headphones into pairing mode, pick them under Nearby. They reconnect by themselves later.

## Wi-Fi somewhere else

Parent mode → **Wi-Fi** lists the networks nearby. Pick one, and Helma shows a QR code for a page where you type its password on your phone. When Helma has no Wi-Fi at all, it opens a small hotspot of its own for that step. Everything on the shelves plays without Wi-Fi.

## Spotify

Optional. It needs Spotify Premium and a personal Soloist API key from [Spotify's developer dashboard](https://developer.spotify.com/dashboard/soloist).

1. On the Manage library page: New → From Spotify, and paste the key. It stays on your Helma.
2. In the Spotify app on a phone on the same Wi-Fi, choose **Helma** as the speaker, once.
3. Play an album, playlist or audiobook to Helma and save it to a shelf, from Helma's now-playing screen (Y) or from the page. Or paste a Spotify link on the page.

Saved items sit on the shelves like the others and start without a phone, as long as Helma has Wi-Fi. Spotify plays one stream per account: playing on the same account elsewhere stops Helma.

Read Spotify's [Developer Policy](https://developer.spotify.com/policy) before using this: the key and its terms are yours.

## The learning games

Learn on the home screen: eight spoken games for numbers, the clock and letters, for a child of about five or six. Y on the Learn screen switches between English, German and Swedish. Parent mode → Learn shows what your child knows so far.
