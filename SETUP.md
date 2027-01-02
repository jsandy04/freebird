# Setting up Freebird

## The easy way

Open the ChatGPT app on your Mac, start a new Codex task, and paste this:

> Please set up Freebird on this Mac. Follow the steps for the assistant at https://raw.githubusercontent.com/jsandy04/freebird/main/SETUP.md. Explain things simply, one step at a time.

It does the installing. You click a few buttons when it asks.

## The other way

Open Terminal, paste this, and press Return. Then follow the window that opens.

```sh
curl -fsSL https://raw.githubusercontent.com/jsandy04/freebird/main/install.sh | sh
```

## What you need

- A Mac with an Apple chip, on macOS 26 or later
- The ChatGPT app, signed in to a paid plan (Plus is enough)

---

## Steps for the assistant

You are helping someone who isn't a computer person. Give one step at a time, in plain words, and wait until it is done. Never ask for a password, a code or an API key: the person types those themselves, only into ChatGPT or macOS.

1. **Look first.** Read `install.sh` in this repository so you can say in one sentence what it does: it downloads the app, checks the download, puts it in Applications and opens it.
2. **Install.** Ask for a yes, then run:
   ```sh
   curl -fsSL https://raw.githubusercontent.com/jsandy04/freebird/main/install.sh | sh
   ```
   If it stops, read its message to the person in plain words. Don't work around it.
3. **Setup window.** Freebird opens a window that starts with "Hi, I'm Freebird!" They click **Let's go**. It shows one thing at a time, skips what is already done, and moves on by itself. You can't click these for them:
   - *Sign in to ChatGPT*: usually already done. If not, they click **Sign in**.
   - *Let me use your apps*: click **Open the list**. macOS opens a page in System Settings. Turn on **Freebird** there. The page is called **Accessibility** on macOS 26, **Device Control and Data Access** on 27.0 to 27.2, and **System & App Protection Override** from 27.3. On 27.3 they click **+**, pick Freebird, then choose **Override System Protections**. With **Choose Apps** instead, Freebird can only help in the apps they pick.
   - *Let me hear you*: click **Turn on my ears**, then **Allow**. Someone who would rather type can click **I'll just type**.
   - *Let me see pictures too*: optional, with **Skip this** next to it. It helps with pages that are mostly pictures. macOS calls it Screen Recording and may ask to reopen Freebird.
   - Understanding speech needs a short download. It happens by itself.
4. **Check.** Run this and fix anything that says `NOT YET`, except the optional one:
   ```sh
   /Applications/Freebird.app/Contents/MacOS/Freebird --doctor
   ```
   If the app went to the person's own Applications folder, use `~/Applications/Freebird.app/Contents/MacOS/Freebird --doctor`.
   Then they click **Next** and choose whether they'll mostly talk or type, and a voice.
5. **Free up the shortcut.** If they used Skydive, it also opens with Control + Space. In the ChatGPT app, open **Settings**, then **Keyboard shortcuts**, and under **Skydive** pick something else.
6. **Hand over.** Tell them to click **Say hello**, or hold **Control + Space** and talk, or tap it and type. Show them the bird at the top of the screen near the Wi-Fi: one click shows it, another puts it away. The tab on top of the card makes it smaller or bigger. Then stop. Freebird introduces itself from there.

It speaks with a natural ChatGPT voice, which uses a little of their plan while it talks. The speaker button turns it off or picks another voice, including the Mac's own free one.

Don't change other settings, don't open the person's email or files, and don't edit anything in `~/Library/Application Support/Freebird`. That folder is their private memory.

**To update:** nothing to do, it updates itself. To do it right away, open the menu (the three dots), then **Settings**, **Updates and help**, **Check for a new version**. **To remove it:** quit Freebird, drag it from Applications to the Trash, and delete the `~/Library/Application Support/Freebird` folder. That is everything it keeps: it cleans up its own old files, and leaves nothing anywhere else.
