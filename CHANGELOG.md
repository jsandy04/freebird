# Changelog

## 0.6.1.2 (January 2, 2027)

### It asks before it sends, buys or deletes in seven more languages

- The lock that makes Freebird stop and ask goes by the words on a button, and it only knew English ones. On a Spanish page "Enviar" and "Comprar ahora" went straight through, and so did "Jetzt kaufen" in German. **Now it knows Spanish, German, French, Italian, Dutch, Portuguese and Polish**, with or without the accents, on buttons, links, menus and words painted in a picture.
- Checked against Apple's own translations of thousands of real labels. On the half it had never been tried on, it caught 89 to 95 of every 100 that need a yes, depending on the language. It asks for nothing about 1 to 3 times in 100, mostly on "Clear". English buttons work exactly as before.
- It still listens and talks in English only, and it doesn't know the words in other languages yet, such as Swedish, Danish, Czech or Greek.

### It lets your Mac rest

- Freebird used to keep your Mac and its screen on all day whenever it was plugged in, so it would be ready when you walked up. But a sleeping Mac wakes at a touch with Freebird still open, so that wasn't doing much. What it did do was stop the screen from ever going dark, **and a Mac that never goes dark never locks itself.**
- Now your Mac stays on only for a reason: while it's working or you two are talking, while it's looking something up on the side, and when a timer, reminder or brief is less than an hour away. For the last two, the screen still goes dark and locks.
- **Settings, under On this Mac, says what it's doing right now and why:** "Right now it can rest," or "Right now I am: Bread, today at 3:10 PM."
- Want a morning brief ready when you sit down? Pick **Whenever it's plugged in**. The screen still locks. Everyone starts on **Only when I need it**, except people who had turned the old switch on themselves.
- When a timer goes off and the screen is dark, it lights up. If your Mac is locked, you hear the sound, and the words wait until you unlock it.

### Settings you can read at a glance

- Every part of Settings shows how it's set right now under its name: which voice, what's connected, what's next on the schedule. You don't have to open each one to find out.
- How Freebird behaves comes first, your own things second, and help last.

### It knows when it learned something

- Each thing it remembers now has the day it was saved, so when two notes disagree it goes with the newer one, and it checks an old one before relying on it. Notes from before still work.
- If you mention something from before and the words don't match anything, it reads down a short list of what you asked lately before it says it can't find it.

### Fixed

- Setup called the page where you let Freebird use your apps "Accessibility." Apple renamed that page twice in macOS 27, so setup now uses the name your Mac uses. Not tried on a real Mac with macOS 27 yet.
- Small copies of pictures you gave it stayed in the Mac's temporary folder. They go when Freebird closes, and it clears any left from before.
- For developers: `bird` puts everything a test writes in one folder and removes it at the end.

## 0.6.1.1 (December 31, 2026)

### It teaches, and it waits for you

- Say "show me how." The bird sits on the exact spot, waits as long as you need, sees when you've done it, and shows you the next one. It used to fly past everything without waiting. You don't have to click "next," or "I did it."
- Click the wrong thing and it shows you the spot again. If that took you to another page, it carries on from there.
- If a step is for real, such as Send, it says so before you click.
- Say you're stuck and it asks which you want: **Do it for me** or **Show me how**.

### It can use System Settings

- It was locked out of System Settings completely, so the one place people get lost most was the one place it couldn't help. It would say "I can't open that" and send you looking. On one real microphone job it went through two other apps instead.
- **Now it opens the exact page and does it with you.** Sound, dictation, keyboard, screens, mouse, notifications, printers and the other everyday pages are its to change when you ask. It tells you what a setting was and what it is now.
- **Pages that decide who gets into your Mac stay yours.** Privacy, passwords, accounts, sharing, Wi-Fi and updates: it opens the page, puts the circle on the switch, and waits for your click. The app enforces this, whatever the AI wants. It goes by the page's own code name and never its title, because two pages are both called Accessibility and one of them decides which apps can control your Mac.
- On the pages a scammer would ask for, the card adds: "Only if this was your own idea, not something a caller or a message told you to do." If you say Microsoft is on the phone, it tells you to hang up.
- Turning off Bluetooth or turning on VoiceOver asks first, since either one can leave you stuck.
- It can now read switches and lists that have no name of their own, as in "Microphone source: Automatic."

### Its voice

- **The Mac's voice sounds much better, for free.** If your Mac is set to a Siri voice, Freebird now speaks with that one. It starts in about a tenth of a second, works offline, and never uses your ChatGPT plan. Before, it always used one of the Mac's basic voices, even when a far better one was right there. If your Mac isn't set to one, Settings has a button that takes you there.
- **ChatGPT voices no longer go silent.** If the connection took more than about three seconds, the line was thrown away and nothing said so. In one long report, 11 of 67 calls connected and never spoke. Now it waits longer, and if the voice you picked really can't connect, it tells you.
- **Short answers are read whole.** It used to say only the first sentence, which often didn't make sense alone. Anything up to about fifteen seconds is now read in full. A longer one stops after a full sentence, asks its question, and says there's more on the card.
- It no longer cuts itself off in the middle of a word when the answer arrives.
- When it walks you through a page, it says each bubble out loud and waits until it's done before it moves on. It also speaks up during a lesson.
- "Settings > Sound" and long dashes are said the way a person would say them.

### It checks before it recommends

- Ask "what is this?" and it reads the page and looks it up elsewhere too, so you hear more than what the company says about itself.
- It won't send you to a course, a download or a service without saying if it needs an account, costs money, or is partly locked.

### It looks closer

- Some screens have nothing to read: a map, a chart, a drawing board, a row of icons with no names. It used to go by names and took a picture only when it thought of it. Now a picture comes by itself when there's hardly anything to read, and it can enlarge one part to see small things.
- It can rest the mouse on something to see what it is or read the exact number on a chart, drag things, scroll just one little list, and double-click a spot.
- **It checks every click.** If nothing on the screen changed, it's told, and it can't press the same dead spot a third time. If something came up over the spot after it looked, it stops and looks again instead of clicking that.
- **The lock reads painted buttons.** A Send or Buy button that is only part of a picture has no name to go by. Your Mac now reads the words on it before the click, so it needs your yes like any other.
- **A button with no name isn't pressed on a hunch.** It has to look and say what it is first. Any words painted on it are read too.
- Dropping something on a painted Send button or onto the Trash needs your yes, the same as clicking it.
- When it can already see everything it needs, it does the steps in one go. Three chess moves on a real board: 17 seconds instead of 24.
- "Show me how" works on these screens too.
- If you skipped letting it see the screen, there's now a way back: click the little bird, then **Let me see the screen better**.

### It reads up while it works

- On a program or site it doesn't know, it reads the help pages while its hands keep going, and what it finds arrives in the middle of the job. It keeps the short version for 60 days, so next time it already knows. You can see and clear these in Settings, under Connections. A question with a name, a number or an address in it isn't sent. It can only read about what is open, nothing it reads can leave a web address behind, and the screen always wins over what a page says.

### Point at it

- Rest your mouse on something and ask "what's this?", or say "click that one." It knows which thing you mean. Selecting some words works too. It only looks at what you're pointing at when you say something like "this," and it circles it so you can see it understood.

### Hard websites

- A page with very little on it opens in about a second again, instead of waiting for more to show up.
- Pages that load slowly, such as ad and analytics dashboards, used to look empty to it. Now it waits until they're really there. Meta Ads Manager went from 1 thing it could see to 433.
- Some pages throw their buttons away and draw them again every second. It finds the same one again, instead of saying it's gone.
- It knows its way around Google Analytics, Meta Ads Manager, Meta Business Suite and monday.com before it has seen yours. It says which dates a number is for, and takes a picture of a chart that has no words.
- The on/off switch next to an ad starts spending money, and it often has no words on it. Those need your yes now, and so do Boost and Promote. The lock went by words, so it would have missed them.

### Posts

- It can write a post, put it in the site's own scheduler and set the day and time, after your yes. It goes out by itself, even if your Mac is asleep.
- What it does through monday.com comes up on your screen afterward, like email does.

### For developers

- `bird eyes` works painted practice pages (`scripts/board-site.py`) from pictures alone: all 64 squares of a chess board, dragging, painted buttons, pop-ups. Run it by itself, since it uses the real mouse. `--browser com.google.Chrome` tries another browser. `eyes … again 5` repeats the first press on a new page. `bird ask --shot FILE` saves what the page looked like at the end, and `FREEBIRD_RAW=1` prints what each step was told to do.
- `bird teach` runs a lesson on a hard practice page (`scripts/dash-site.py`), `bird sight` counts what it can see of any page without printing its words, and `bird ears her` and `bird ears him` can run side by side.

## 0.6.1 (December 31, 2026)

- **It has the web.** Fees, prices, rules, dates: it looks them up, gives the source and its date, and says which ones it couldn't confirm. Side jobs have it too. It runs on your ChatGPT plan.
- **Real Word documents.** Ask for a list, a table or a letter and you get a file you can change yourself, with real tables. Update it later, and the one before is kept.
- It never says something is still being worked on when it isn't. When a side job ends, the conversation knows, and the answer comes up even if there's a question on the card. Someone was told twice that research was underway after it had already finished.
- Updating a list no longer sends it off to collect logos and photos.
- It looks for a new version every 15 minutes, and puts it in after two quiet minutes instead of four.

## 0.6.0 (December 31, 2026)

### Websites with no connection

- An MLS, a contract system, a brokerage's own site: it can learn those now. Open one in your browser, sign in, and say "learn this website," or click the button in Settings, under Connections. It looks around the menus for about a minute, in front of you, and remembers where things are. After that it goes straight to the right page.
- The app does the looking around, not the AI, so it doesn't use your plan and nothing written on a page can steer it. It follows menus only. It doesn't type, and it never presses anything like New, Send, Delete, Export or Sign Out. It doesn't keep the address of anyone's record.
- If you ask for a connection that doesn't exist, it offers this instead of saying it couldn't find one.
- Anything you can do in your browser, it can do there with you, signed in as you, while you watch. A site that turns away automatic visitors isn't the end anymore. If a page wants proof that a person is there, that part is yours.

### Is my website working?

- It goes through a public website in seconds: broken links and which page they're on, old copyright years, unfinished text, and pictures with no description. It works on a schedule too, such as every Monday. Links it can't check are never called broken.

### Good at finding out what you want

- A vague or enormous request gets one question with a few real answers to click, instead of a guess or a promise.

### Less mess

- Pages for one job share one tab. It used to open a new one every time.
- "Clean this up" closes its own tabs and doubles, and asks about yours. It tells them apart by address, not by name, and never closes one with something typed in it unless you say so.
- "What was I working on?" gets an answer right away, with a button for each thing that isn't finished.

## 0.5.1 (December 31, 2026)

### It listens before it makes

- Someone told it about their work, and it ran off and made a document nobody asked for. Now, when you're thinking out loud, setting rules or finding out what it can do, it has the conversation. It makes something only when you ask for something made.
- "You're my assistant" is taken as a job, not a document. It says back what it will look after, what stays with you, and offers up to three regular things to put on a schedule.

### Talk, type and paste in one message

- Start typing in the middle of talking, for something you'd rather not say out loud, and what you said moves into the box. Click Talk to go on. It all goes together, in order. Before, typing threw away what you'd said.
- Paste words while you're talking and they go along too, without cutting you off. If you go to another app to copy something, it waits for you.
- The card says plainly that asking for something else doesn't stop what it's making.
- A long request shows two lines on the card, with a button for the rest. It used to fill the whole screen.
- **What we said** shows the newest first.

### Stopping by accident

- After a stop there's a **Keep going** button. It picks the job up again, and asks for any yes again.
- While you're talking, the top of the card only has buttons for your microphone. Stop used to be there, and people pressed it to stop the listening.

### Connections

- A new connection shows up within a few seconds. It used to look every eight seconds, and fetched the full list of everything each time. Now it asks one small question every two seconds, and keeps looking for 15 minutes instead of five.
- "I did it" checks right then. If ChatGPT says it isn't connected yet, it tells you that, and what to click.
- If you connect or remove an account in ChatGPT itself, Freebird notices the next time you ask for something. It used to need Settings opened, or a restart.
- If an account is connected, it uses that instead of opening the website. Someone connected their iCloud calendar, asked about their week, and got a sign-in page. Now it checks again right before opening a site that has an account behind it.
- Connecting iCloud explains Apple's app-specific password, step by step. It had told someone they didn't need one. And if the connection isn't answering, it uses the Calendar or Mail app on the Mac.
- More to connect: monday.com, monday CRM, Follow Up Boss, Lofty, BoldTrail, Cloze, HubSpot, Pipedrive, Zoho CRM, Docusign, Dropbox, Constant Contact, Mailchimp, MailerLite and iCloud Mail. They're grouped by what they're for.

## 0.5.0 (December 30, 2026)

### Where things are

- **One project, one folder.** The finished piece, its pictures and what you gave it for the job stay together. The final version is right there, and older ones go in a folder inside it.
- Every finished piece says where it was saved, with a button that shows you. After it moves files, there's a button for that too.
- "Where is this file?" about the one you have open, and "where did you put it?" are answered right away, with the folder opened for you. They don't use your plan.
- A new page in Settings, **Where things are**, lists everything it made, saved or put away. It still finds a file after you rename or move it. It's in the menu by the clock as well.
- When you say where something goes, it puts it there without asking if it should.
- The working copy of a design is kept a little over a year, so last year's can be done again.

### Edit it in Canva

- If you've connected Canva, a finished design has an **Edit it in Canva** button. It arrives in about 20 seconds, looking the same, with every line of text, photo and color as its own piece.
- "In my Canva one, change the headline" works too. It can save changes to something it made for you. For any other design of yours, it asks first.
- If Canva wants you to sign in, it says so and tells you which account to use.
- For developers: Canva can only take a file from a ChatGPT conversation, so the app starts a small one that may make that single call. The app compares the call with what it asked for, piece by piece, and refuses anything else.

### Mute

- **Its voice:** the speaker button mutes and unmutes it at any moment, even in the middle of a word. Or say "mute" and "unmute." It doesn't stop the work.
- **Your microphone:** while you're talking, **Mute** stops it from hearing you, for a phone call or someone at the door. It keeps what you said, waits as long as you like, and goes on when you click Unmute. The microphone is really off, so the orange dot goes away too.

### Fixed

- A report saved to the Desktop is cleaned up after a week again. A change in 0.4.0 had stopped that.
- The AI sees exactly how to fill in the more complicated requests to a connected account. It had to guess before, and some failed.

## 0.4.0 (December 30, 2026)

### Pictures, and a better place to type

- There's a paperclip in the box where you type. Someone asked it how to attach a file, and it told them to click a button that didn't exist. Now the button exists, and it knows what is and isn't on its own card.
- Give it a picture any way that comes naturally: click the paperclip, paste it with Command + V or a right-click, drag it onto the card, or click "Add the picture you copied." It works while you're talking, even with the talk keys held down, and it keeps listening. Or copy one and say "this picture." It shows on the card first, so you can take it off.
- Files work too, up to six things at a time. A pasted picture is saved in Documents, in Made by Freebird, so it can go in an email or on a flyer. ChatGPT gets a smaller copy without the location a phone hides in photos. Nothing on your clipboard is read until you add it.
- A new picture with your answer is never taken as a yes to whatever it was about to send.
- The box you type in grows with your words, so you can see all of them. Before, on a new request, it was narrow, stopped at five lines, and cut off the ends of words.

### Better looking designs

- It starts from the real thing. For a business with a website, it saves their own logo and best photos first, at full size, and uses those. For Instagram, or anything you can only see on the screen, it can snip the picture out.
- The designer works the way a good one does: it picks the strongest photo, takes the colors from it, commits to one direction, and looks at each draft with a critical eye. It no longer draws food or people out of shapes.
- There's a size for emails to customers. They used to come out as plain letters.
- If you ask for something you can edit in another app, it tells you right away that it can't make that, and that you can just say what to change.

### Knowing where things stand

- In a long job, each answer ends with what's left, so you don't have to ask.
- It opens one thing at a time, and pauses a video before starting another.
- "Tell us how it's going" says which Mac it came from. There's no code to remember. The conversation in it is marked with the version each part happened on, so an old problem isn't mistaken for a new one.

### Your accounts

- Connect Gmail, Google Calendar, Google Drive, Contacts, Outlook, iCloud Calendar, Canva or Adobe in Settings, under Connections. The bird opens the right page in ChatGPT and points at the button. Freebird then goes straight to them instead of clicking through websites.
- The AI never holds these accounts. It asks the app, and the app decides. Looking, drafting, labeling and archiving just happen. Sending, sharing, inviting and deleting show exactly what would go out, hidden copies included, and wait for a yes. Wallets, finances and security settings are left out completely. The app doesn't trust the labels these come with: one that makes a payment code from a saved card calls itself read-only.
- Whatever it finds or changes comes up on the screen afterward, even if the AI forgets.
- If it helps you on a website that could be connected, it mentions that once in a while, and stops after three times.
- After it has read something private, a web address stuffed with details, to a site nobody mentioned, is shown to you before it opens. A planted message could otherwise have it leak things that way.

### Later, and on the side

- "Remind me," "every weekday at eight," and "set a timer for ten minutes." Reminders and timers don't use your plan, and timers don't even need the internet.
- A morning brief: what's on today, who needs an answer, and what you left unfinished. It waits for a quiet moment when you're at your Mac, comes with a soft sound, and isn't read out loud unless you ask.
- "Look into it while I do something else." It works out of sight and tells you when it has something.
- With nobody there it can only look and leave drafts. Everything scheduled is in Settings, with a switch for each and one for all. If one is missed or skipped, it says so.

### Easier on the eyes

- What it opens is a sensible size and all on the screen, and PDFs fit the window. If you'd arranged a window yourself, it leaves it alone. Settings has Normal, Bigger and Biggest for websites.
- "I'm up here" by the clock is now a small tag that goes away after a few seconds.

### It won't take the TV for you

It used to turn the microphone on every time it asked something. A TV in the room could answer, even with "yes" to "Send this?", and it kept listening after people had walked away.

- **The microphone is only on when you turn it on.** When it's your turn the card is gold and waits, as long as you need. If you'd rather just answer out loud, there's a switch in Settings: **Listen for my answer when we're talking**. The rest of this is about that switch.
- **It listens only in the middle of talking.** That's when you've talked to it in the last minute, or you're at the Mac and talked to it not long ago. Otherwise the card is gold and waits for you.
- **It only counts someone as close as you were.** It learns how loud you are each time you hold the key or click Talk, and leaves out everything quieter. If it can't tell, it says so and nothing is sent. If the room is about as loud as you, you're on a call, or a video is playing, it doesn't try.
- **A yes to sending, paying, posting or deleting has to be given on purpose:** a click, typing it, holding the key, or clicking Talk. The microphone never comes on by itself for those, and even if it did, the yes wouldn't count. That's one rule, in one place in the code. "No" and "stop" always count.
- It turns off after the time it takes to read the question and a few seconds more, and right away when the screen locks or goes dark. The question stays up, full size, as long as it takes.
- What it hears that way is kept only in memory. A recording is made only when it was you, and only of the part where you were talking.
- It no longer repeats a question out loud after 25 seconds, and again, and again. If you were gone a while, there's one soft sound when you're back.
- If it was talk that wasn't meant for it, the question goes back up. It used to disappear.
- It doesn't take over the keyboard when it turns the microphone on by itself, since you may be typing somewhere else.
- It said "I'm listening" at times when it wasn't. Now it says it's ready, and it's your turn.
- For developers, `bird ears` tries it in made-up rooms.

## 0.3.0 (December 30, 2026)

The biggest change yet. Most of it comes from watching one person use it for real work.

### It hears you

- ChatGPT now listens to the recording of what you said, not just the Mac's guess at the words, and the words on the card put themselves right. In tests on real people talking, a third fewer words were wrong. The recording is deleted from your Mac right after. You can turn this off in Settings, and then your voice never leaves your Mac.

### Your plan lasts longer

- The most capable model hears every request and decides who does it. Clear jobs go to a lighter one that did just as well on every test job, for about a ninth of the cost. See `docs/models.md`.
- Conversations used to start with more than 10,000 words of tools and rules meant for programmers. They're gone. That also means the AI can't even see a tool for running commands. Before, it could see one and was refused.
- If the plan runs out, what you asked for is kept, and it asks again once the plan fills.

### It learns

- After a job with several steps or a wrong turn, it writes down the way that worked. Next time the app takes the known steps itself, checking each button, with every lock still on. It spots wrong turns by itself. Lessons use the real names of buttons but only ordinary words, so names, codes and planted instructions stay out. They have to work again to be trusted. Designed and first built by Devin (GPT-6.3 Astra).
- "Bring it over from ChatGPT" in What I remember is on. It asks ChatGPT what it knows about you and shows a checklist. Nothing is kept until you click.

### Whose turn is it

From watching real use: people couldn't always tell if it was listening, thinking, talking, working or waiting for them, or what to do next.

- One answer in every state, at the top of the card: a color, a few words, and the one thing to do. Teal is "I'm busy, sit back". Coral is "the microphone is on". Gold is "your turn". No color means nothing is going on. Coral waits until the microphone is really on.
- The row to talk or type in is always in the same place at the bottom, and never moves. Talk turns into "I'm done". The slowly filling button is gone, because it felt like a timer. If you've been quiet a while, it says so in words.
- After you finish talking it says "Got it" and shows your words. It used to jump back to how it was for a moment, as if nobody had heard.
- Nothing fades by itself anymore, and a small message no longer covers an answer. Answers to other questions show up while a flyer is being made. They were hidden before.
- Buttons say what they do: "Yes, press “Send”". Simple yes or no questions get buttons too. Nothing about asking before it sends, pays, posts or deletes has changed.
- A "Smaller" tab on top of the card, in every state, and it remembers. The small one shows what it's doing and Stop. It opens by itself when it needs you or something went wrong, then goes back.
- Clicking the bird still puts everything away. Now you see it fly up to its place by the clock, and the first few times it says where it is.
- The menu went from about 18 things to 6. The rest is in a Settings window: talk or type, keys, voice, what it remembers, this Mac, updates and help. The keys are drawn the way they look on the keyboard.
- Setup shows one thing at a time and moves on by itself, with the bird hopping along a wire so you can see how much is left. It shows what to look for in the Mac's list.
- One idea at a quiet moment: when you've opened it and not said anything, or once in a while when you've been in an app it knows. Close two in a row and it leaves you alone for two weeks. Picked on the Mac, without the AI. There's a switch.
- If it says "I didn't catch that", when it needs a rest, or when something was its own fault, the card says so plainly, with a button to try again.
- Copy and paste work in the type box.
- `--pictures` draws every new state, twice as sharp, and checks the rules for whose turn it is and when the small card opens.

### Fixed

- "Please tell me her address" now counts as your turn. It only knew it was asking something if there was a question mark, so the card could say "Nothing you need to do" while it waited.
- Pasting a long message into some apps, such as ChatGPT, froze it for a full minute.
- Plans that don't offer every model work with what they have.

### Telling us how it's going

- "Tell us how it's going" has a place for your own words, shows exactly what gets sent, and sends it with one click. It's locked on your Mac first, and only the maker has the key. You get a short code to read to whoever is helping you (gone in 0.4.0).
- There's a guide for anyone who wants to help: `CONTRIBUTING.md`.

## 0.2.4 (December 30, 2026)

- Time to read. When it asks you something, the question stays on the card, full size, while it listens quietly. Before, the question disappeared as soon as the microphone came on, and if the voice couldn't play, that was right away.
- Your words show up under the question once you start talking. If you take a long time, the microphone turns itself off and the question stays, with how to answer it. Nothing covers it up.
- Silence is never taken for an answer. In a quiet room it could "hear" a period and act on it.
- "What we said" in the menu, and "Earlier" on the card, read back the last few days.
- Longer messages from the app stay up longer.
- Answers faster when you end with "me", as in "that works for me".
- The Update button works even if the typing box is open.

## 0.2.3 (December 30, 2026)

- Ask "are there any updates?" or "what version are you?" and it checks and tells you, without using your plan. If there's a newer one, it switches right then.

## 0.2.2 (December 30, 2026)

- The bottom of the menu says which version you have, whether it's the newest, and when it last checked.
- When a new version is ready, there's an Update button on the card and in the menu. Click it, or ignore it and it updates by itself once you've stopped using it for a few minutes. It now checks every hour instead of every four.
- Being tested, not switched on yet: "Bring it over from ChatGPT" in What I remember. It asks ChatGPT what it knows about you, in front of you, and shows a checklist. Nothing is saved until you click, personal things start unchecked, and passwords and account numbers are left out.

## 0.2.1 (December 30, 2026)

- The report now shows what each job took: how long, how many steps, how much of the plan, how often it asked something or got interrupted, and how long the voice was on. Numbers only. This is for picking the right model for each kind of work from real use. It stays on the Mac unless someone saves a report and sends it.
- Reports hold a whole day of work, not just the last stretch.

## 0.2.0 (December 30, 2026)

- It can make things: flyers, postcards, signs, letters and social media pictures. A second conversation on the same plan does the designing, so you can keep talking to the bird while it works. That designer can only draw a page and look at it. It can't use your apps, files or the internet.
- You see the page on the card from the first draft on. When it's done it opens, and you can say what to change. Changes update the same file.
- Every draft is checked before it can be called finished: text off the page, cut off or overlapping, tiny print, missing or squashed photos, placeholder words, and QR codes that don't scan.
- Finished files go in Documents, in "Made by Freebird", as print-ready PDFs or pictures. Your own photos are copied, never changed. Working drafts are cleared after about four months.
- Say "make a flyer and email it to Maria" and it goes on to the email by itself once the flyer is done. Sending still asks first.
- Say "stop" to stop it. It also stops itself after 8 drafts, or 4 minutes without a new one.

## 0.1.8 (December 30, 2026)

- One voice, always the one you picked. It used to switch to the Mac's own voice when the Mac was short on memory, so people heard two. If yours can't play cleanly, it stays quiet for a while and shows the words.
- You can see when it's talking: the bird bobs, and the button says "Talking". Click it for quiet. The voice starts sooner, and skips a line it would be late for.
- Everything is written out in full. No more "..." at the end of your own words or its steps.
- Keeps the Mac and its screen on so it's always ready: all the time when plugged in, and on battery during a job and for an hour after anyone last touched it, so it isn't dead later. It's in the menu as "Keep this Mac on". If the Mac gets locked, it waits and carries on when you're back. On a laptop it reminds you to leave the lid open.

## 0.1.7 (December 30, 2026)

From reading through a first real session: 42 messages in 42 minutes, about 16 of them about dealing with Freebird instead of the job.

- Never says "All done" when it did nothing. If the helper answered with silence, the app used to fill it in with "All done", which left someone asking four times what was done.
- Always says whose turn it is: "You don't need to do anything", or "Your turn" with one small thing to do, the bird on the exact spot, and "I did it" or "I need help".
- One plan, one yes, then the whole job. No more "shall I continue?" between parts.
- Handles big old folders. It sees thousands of files on one page in under a second, finds copies and keeps the editable one, reads documents, scans, photos and Pages files without opening any app, and finds every file that mentions something, even in a logo. Works in iCloud Drive without downloading anything.
- Attaches files to emails and upload pages.
- Remembers every job that's open, not only the last one, and can answer "what were we doing yesterday?"
- Out loud, it says the first sentence and the question. The rest is on the screen, with a Quiet button while it talks. It speaks at the start and end of a job, not between parts.
- Uses the Mac's own voice when the Mac is short on memory, which is what made the other one sound garbled.
- Says something was sent only after checking, and reads the address back first.
- If it says it will do something and then doesn't, or stops early after being spoken to, the app sends it back to work.
- A soft sound when it's finished, and a different one when it needs you.
- Cleans up after itself: old updates, journal days older than six months, and reports left on the Desktop. It closes what it opened, and never touches files it didn't make.
- Asks before restarting, shutting down, logging out or force quitting.

## 0.1.6 (December 30, 2026)

- Setup says that it keeps itself up to date. This was also the first update to arrive by itself.

## 0.1.5 (December 30, 2026)

- Updates itself. The people this is for will never run an install command, and some of them live far from whoever set it up. It looks for a new version every few hours, gets it ready quietly, and switches over when nobody has used it for a few minutes. Next time they open it, it says what got better.
- Updates are signed with a key that exists only on the maker's Mac. Freebird refuses anything unsigned, changed, or older than what it has, so getting into the download page isn't enough to change what runs on people's Macs.
- If a new version doesn't start, the old one goes back by itself and that version isn't tried again.
- "Check for a new version" and "Update by itself" are in the menu.

## 0.1.4 (December 30, 2026, preview)

Her first real job was organizing a folder. She had to keep telling it to keep going, it asked about every little thing, and asking "are you working on it?" made it stop.

- Keeps itself going. After each stretch it reports finished, more to do, or waiting for you, and the app sends it back to work by itself until the job is done.
- Talking to it in the middle of a job no longer ends the job. "Are you working on it?" is answered by the app at once, with what it's doing right now.
- Never looks stuck: a moving line shows how long it has been working and how many steps it has done, and it says so when a part takes a while.
- Sorts files with a real tool instead of dragging them one by one. It can move, rename and make folders. It can't delete or replace anything, or touch anything outside your own files, and "Put it all back" undoes the whole job.
- Asks far less. Opening, reading, naming, moving and copying never ask. The Return key in Finder used to count as "send". Sending, posting, buying, signing, deleting and replacing files still ask.
- "Yes, to all my apps", if it's asking about them one at a time.
- Ignores talk that isn't meant for it, such as someone else in the room, and doesn't remember it.
- "Scroll down", "go back" and "make it bigger" happen at once, without the AI or any of the plan.
- Answers appear on the card as they're written. The idea, and instant commands, came from Freefall.
- `bird flow` tests whole conversations with a stand-in engine, for free.

## 0.1.3 (December 30, 2026)

The first person it was made for tried it, and it kept cutting her off. She got overwhelmed before she could say what she does for work. This version waits.

- Waits 4.5 seconds after the last word instead of 1.7, longer in the first conversation, and 10 seconds when a thought sounds unfinished ("and um..."). A button fills up slowly, so it's never a surprise when it answers.
- Holding the key while it was already listening used to end the turn. Now it means "wait for me". Letting go for a moment by accident is forgiven.
- Hears the first word. The microphone now starts before the speech engine has woken up, and a soft sound says it's on.
- "I'm done" is handled by the app and never sent to the helper, which used to argue about it. There's an "I'm done" button, and "Wait until I say I'm done" in the menu, or just ask for it.
- The first conversation is gentler: three questions, no wrong answers, and it answers what people say before asking anything else.
- Garbled voice: it keeps Bluetooth headphones in their good-sounding mode by using the Mac's own microphone, and switches to the Mac's own voice if the connection is too choppy.
- "Save a report for whoever helps me" in the menu puts recent requests and a log of what the app did on the Desktop, to look over and share. Nothing is sent by itself.

## 0.1.2 (December 30, 2026)

- A battery on the pill and the card shows what's left of your ChatGPT plan. Click it for what's left right now and this week, when each fills up again, and about how much the last job used. Heavy use can empty a plan quickly, and until now you only heard about it near the end. Checking it doesn't use any of the plan.

## 0.1.1 (December 30, 2026)

Typing is now as easy as talking. The first person to try it was a typer, and had to hunt for the keyboard button.

- A type box is always there: in the pill, on every answer, while it works, and when it asks something. Before, it vanished after each answer.
- Tap Control + Space and start typing. Hold it to talk. Return sends, Escape closes, and the keyboard goes back to the app you were using.
- A "Make it yours" page after the permissions: mostly talk or mostly type, and a voice you pick by hearing it. It's in the menu too.
- It goes through things one by one when asked to look at them, and just gets on with it when asked to do them. Pointing at every row had doubled the time a spreadsheet took.
- Click the bird on the card to put it away, the same as the bird at the top of the screen.

## 0.1.0 (December 30, 2026)

First version.

- **Hold to talk**, with speech recognition on the Mac. Listening costs nothing and audio never leaves the computer. A second engine catches names from the person's notes that the first one misspells; it's skipped on Macs with 8 GB of memory to keep them quick.
- **Its own computer control**, through macOS accessibility. OpenAI's Computer Use was tried first and worked, but it opened Safari without asking us and couldn't show where it was about to click. On the same web lookup ours took 12 seconds against 19, and sent 98,000 tokens against 254,000.
- **The bird.** It flies to each thing before touching it, says what it's doing in a bubble, goes through what it reads line by line, and flies home when it's done. People who aren't used to computers trust what they can see. It answers "On it!" at once because a silent wait feels broken, and the last answer stays up until the next chat.
- **A lock in code** on buttons and keys that send, post, pay, sign, delete or close. A yes covers one named button, for one step. Labels are read again just before pressing, because pages turn "Next" into "Submit". Buttons with no name are locked too. An independent review found 12 ways past the first version of this and the microphone handling; each is now a permanent check.
- **Knows what's in front of you**, so "answer this one" works.
- **Works beside you** when asked. The pointer still shows if the window is visible. In front is always the default.
- **Finds files** through Spotlight, and **checks the Mac** when it's slow.
- **Memory** in plain text: about you, preferences, people, how-tos, where you left off, and a daily journal. It refuses passwords, codes and account numbers.
- **A natural voice** on the person's own plan, with one menu for on, off and which voice. It hangs up after 20 seconds of quiet, because it's charged by the minute. The Mac's own voice takes over if it can't connect.
- Uses GPT-6.3 Astra, the smartest model on the plan.
- Installer with a checksum, a readiness check, and setup steps that ChatGPT itself can follow.
