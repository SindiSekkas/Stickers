<p align="center">
  <img src="docs/hero.png" width="100%" alt="Stickers: your own GIF stickers, one shortcut away">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS_14%2B-1D1A18?style=for-the-badge&logo=apple&logoColor=F7F0E1" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-1D1A18?style=for-the-badge&logo=swift&logoColor=F26B47" alt="Swift">
  <img src="https://img.shields.io/badge/MIT-1D1A18?style=for-the-badge" alt="MIT">
  <a href="https://github.com/SindiSekkas/Stickers/releases/latest"><img src="https://img.shields.io/github/v/release/SindiSekkas/Stickers?style=for-the-badge&label=Download&labelColor=1D1A18&color=F26B47" alt="Download"></a>
</p>

Digging your own GIF stickers out of a file dialog every time you want to send one gets old fast. Stickers keeps them one shortcut away: press ⌃⌥S in Slack or any other app, click a sticker, and it's attached to the message you're writing, still animated. You hit send yourself.

## What it does

- **One shortcut.** ⌃⌥S opens a grid of your stickers over whatever you're doing. Esc, the shortcut again or a click outside closes it.
- **Attaches, never sends.** A click or Enter puts the sticker into the message field as a file, so GIFs stay animated. Works wherever you can paste a file: Slack, Telegram, Mail.
- **Favorites and recents.** Star the ones you reach for most and they come first; the last five you used sit on top.
- **Add by dragging.** Drop GIFs onto the window, or put them in `~/Stickers`. PNG, JPEG and WebP work too.
- **Keyboard friendly.** Arrow keys to move, Enter to attach.
- **English and Russian**, switchable from the menu bar.

<p align="center">
  <img src="docs/menu.png" width="380" alt="The Stickers menu: Open ⌃⌥S, Open Stickers Folder, Language with English and Русский, Quit">
  <br>
  <sub>Everything else is in the menu bar</sub>
</p>

## Install

1. Download the `.dmg` from [Releases](https://github.com/SindiSekkas/Stickers/releases/latest). It runs on Apple Silicon and Intel.
2. Open it and drag Stickers to Applications.
3. The build is not notarized, so macOS blocks the first launch. Allow it in System Settings › Privacy & Security ("Open Anyway"), or run:

   ```sh
   xattr -d com.apple.quarantine /Applications/Stickers.app
   ```

Then press **Allow** at the bottom of the window and switch Stickers on in System Settings › Privacy & Security › Accessibility (Device Control and Data Access on the newest macOS). That lets Stickers press ⌘V for you; without it a sticker is only copied and you paste it yourself.

To start it at login, add it in System Settings › General › Login Items.

<details>
<summary><b>Build from source</b></summary>

Only the Xcode Command Line Tools are needed (`xcode-select --install`):

```sh
git clone https://github.com/SindiSekkas/Stickers.git && cd Stickers
sh build.sh
cp -R Stickers.app /Applications/ && open /Applications/Stickers.app
```

`scripts/make-dmg.sh` builds the app and packs it into `build/Stickers-<version>.dmg` (needs `brew install create-dmg`).

</details>

<details>
<summary><b>Keep the permission across rebuilds</b></summary>

macOS ties the Accessibility permission to the app's signature. `build.sh` signs with a certificate named `Stickers Local Signing` if your keychain has one, and with a throwaway ad-hoc signature otherwise, which macOS forgets after every rebuild. To make one: Keychain Access › Certificate Assistant › Create a Certificate…, name it `Stickers Local Signing`, Identity Type *Self Signed Root*, Certificate Type *Code Signing*.

</details>

<details>
<summary><b>Development</b></summary>

One Swift file, no Xcode project: `Stickers.swift` is the whole app and `build.sh` turns it into `Stickers.app`. Strings are English in the code, with the Russian translation in `Resources/ru.lproj/Localizable.strings`.

`Stickers --snapshot out.png` renders the window to a PNG and quits; the screenshots here were made that way, with placeholder stickers. Point it at a test folder with `STICKERS_DIR=/path/to/gifs`: favorites and recents then go to a separate `local.stickers.test` defaults domain and leave your real ones alone.

</details>

## Limitations

Picking a sticker replaces whatever was on the clipboard. If an app pastes only the file name, drag the sticker into it instead.

## License

MIT
