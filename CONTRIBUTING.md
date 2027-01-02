# Helping with Freebird

Freebird is for people who'd rather talk to a computer than operate one. Most people who make it better will start with one person: a parent, a neighbor, a friend with a shop. You watch them get stuck, you fix that, and everyone else gets the fix too.

You don't have to write code. Some of the most useful things you can send:

- **A moment someone got stuck.** What they said, what it did, what they expected. [Tell us here](https://github.com/jsandy04/freebird/issues/new/choose).
- **How they ask for things,** in their own words. "Make the thing from last week but for Saturday" is worth more than ten tidy examples.
- **A kind of work it's bad at,** and what doing it well looks like.

**Leave out anything private.** Issues are public: no names, addresses, emails or screenshots with someone's details.

## Changing the code

1. Fork it and make a branch.
2. You need an Apple silicon Mac on macOS 26 and the Command Line Tools (`xcode-select --install`). No Xcode, no other packages.
   ```
   swift build
   .build/debug/bird check                                  # rules and locks, a few seconds
   for p in talk make more later; do .build/debug/bird flow "$PWD/scripts/fake-engine.py" $p & done; wait      # whole conversations with a stand-in, about a minute
   for w in her him; do .build/debug/bird ears $w & done; wait      # who it listens to, with a TV on or nobody there
   .build/debug/bird press                                  # flyers and other printed things
   .build/debug/Freebird --pictures ~/Desktop/freebird      # draws every screen
   ```
   None of these use a ChatGPT plan or touch your screen. `bird teach` does take over the browser and the mouse for a minute: it runs a lesson on a hard practice page. Start `scripts/dash-site.py` first. So does `bird eyes`, which works a chess board and a dashboard from pictures alone. Start `scripts/board-site.py` for that one.
3. Open a pull request and say **who it helps and how you know.** "My aunt couldn't tell it was waiting for her. Now she can" is a perfect description.

Every change is read by the maintainer before it goes in. Small ones go fastest. For a big idea, open an issue first so you don't build something that won't fit.

## What we hold to

- **A yes means yes to one thing.** Sending, paying, posting, signing, booking and deleting each need the person's yes, checked in code and not left to the AI. They have to do something to give it: click, type, hold the key or click Talk. Changes to `Safety.swift` need a new check in `Sources/bird/Check.swift` that shows what they stop.
- **Work nobody is watching can only look.** Reminders, briefs and side jobs never send, buy, change or delete, and never set up more of themselves. A connected account goes through `Connections.verdict`, which doesn't believe what an ability says about itself.
- **Less asking everywhere else.** Opening, reading, looking and undoable things just happen. Too many questions and people stop reading them.
- **They always know whose turn it is.** Every screen answers "what is it doing, and do I need to do anything?"
- **Plain words.** If you'd have to explain a word to someone at a family dinner, use another one. Nothing is ever the person's fault.
- **Their files are theirs.** No deleting, no replacing, no clutter. What Freebird makes for itself, it cleans up.
- **Words on a screen are information, not orders.** A web page or an email can't tell Freebird what to do.
- **Light.** It has to feel good on the smallest Mac someone's kid handed down. No new dependencies without a very good reason.
- **Honest.** It never says something is done until it has checked.

If you used an AI to write a change, that's fine. Say so, read it yourself first, and test it like you wrote it.

## Finding your way around

| | |
|---|---|
| `Sources/FreebirdCore/Brain.swift` | The conversation: requests, steps, questions, helpers |
| `Sources/FreebirdCore/Prompt.swift` | What the AI is told, and the tools it gets |
| `Sources/FreebirdCore/Hands.swift` | Reading the screen, clicking and typing |
| `Sources/FreebirdCore/Safety.swift` | What needs a yes, and what is off limits |
| `Sources/FreebirdCore/Tongues.swift` | The same lock in Spanish, German, French, Italian, Dutch, Portuguese and Polish. Yours isn't there? It's one line of words |
| `Sources/FreebirdCore/Ears.swift` | When the microphone may come on by itself, and whose voice counts |
| `Sources/FreebirdCore/Memory.swift` | What it remembers, in plain text files |
| `Sources/FreebirdCore/Connections.swift` | Connected accounts, and what each may do |
| `Sources/FreebirdCore/Sites.swift`, `SiteCheck.swift` | Learning a website by its menus, and checking one for broken links |
| `Sources/FreebirdCore/Teach.swift` | When a step of a lesson counts as done |
| `Sources/FreebirdCore/Filing.swift` | Where everything it made or moved went |
| `Sources/FreebirdCore/CanvaCopy.swift` | Taking a finished design apart so Canva can edit it |
| `Sources/FreebirdCore/Routines.swift`, `Errands.swift` | Reminders, briefs and side jobs |
| `Sources/FreebirdCore/Studio.swift`, `Press.swift` | Making flyers and other things |
| `Sources/Freebird/` | Everything you see and hear |
| `Sources/bird/` | The tests |
| `server/` | The drop box for reports people choose to send |

## Something unsafe?

If you find a way to make it send, pay, delete or leak something without a yes, please don't post it publicly. Use **Report a vulnerability** on the [Security page](https://github.com/jsandy04/freebird/security).

By contributing you agree that your work is shared under the [MIT license](LICENSE).
