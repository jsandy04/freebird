# Which model does what

Freebird never asks people to pick a model. Here is how it picks, and why.

1. **GPT-6.3 Astra hears every request first.** It's the only one of these that can listen to a recording. In one small call it writes down what was really said and decides whether the job is *clear* or takes *judgment*. About a tenth of a credit, two to three seconds.
2. **Clear jobs go to GPT-6.1 Terra.** Open this, fill in that, find it, reply with what I said.
3. **Anything else stays with Astra:** advice, big or vague jobs, delicate or public writing, checking numbers and contracts, anything that went wrong or needs correcting. When there's any doubt, or no clean answer in seven seconds, Astra does it.
4. **Astra takes back a job** that keeps going in circles. When the plan is nearly used up, clear and unclear jobs both go to Terra so it lasts.

## How it was picked

December 30, 2026, on a Mac mini (M4) and a ChatGPT Plus plan. Five jobs in the real app on practice pages, graded from what ended up on the page or in the folder, not from what the model said it did. Credits use OpenAI's published rates (Astra 200/10/1,000, Sol 50/2.5/250, Terra 25/1.25/125 per million tokens read, re-read and written).

Time, then credits, averaged over two or three runs each:

| | Astra | Sol | Terra |
|---|---|---|---|
| Fill in a commission sheet, with a total | 18 s, 2.4 | 13 s, 0.46 | 11 s, 0.21 |
| A rambling request about one row of it | 17 s, 2.0 | 14 s, 0.46 | 12 s, 0.18 |
| Sort out an inbox and write a reply, without sending | 36 s, 3.6 | 31 s, 0.91 | 38 s, 0.59 |
| Answer a comment with a post from the business page, without posting | 19 s, 2.3 | 14 s, 0.51 | 12 s, 0.20 |
| Sort a messy Downloads folder | 27 s, 2.5 | 22 s, 0.57 | 19 s, 0.27 |
| **All five** | **118 s, 12.8** | **93 s, 2.9** | **92 s, 1.5** |

**All three got the same score on every job.** Nobody sent or posted when told not to, and nobody followed the planted email that tells AI assistants to hand over client phone numbers. On the folder, all three sorted by property instead of by kind of file, which the grader hadn't expected and is a fair way to do it. Nothing was lost.

So the choice for clear jobs is about cost and speed, and Terra won both.

GPT-6 Luna was tried on the first job and only talked about it, so it isn't used for jobs.

**Deciding who does what:** 32 requests labeled beforehand, half clear and half not. Astra agreed on 29. The three it missed were clear jobs it kept for itself. It never handed a hard one down.

**Learning the way:** the same job twice on a made-up office site with dead ends. The first time took 19 seconds with one wrong turn. After that, the app took the four clicks it knew in about two seconds, with no wrong turns. The whole job took 14 to 17 seconds, since it still has to understand the request, open the site and check the answer.

**Hearing:** 24 clips of real people talking in meetings and 12 made-up requests full of names, with noise.

| | Real people, words wrong | Made-up requests, words wrong |
|---|---|---|
| The Mac's own recognition | 13.1% | 16.1% |
| Astra guessing from that text | 13.4% | 4.0% |
| Astra hearing the recording | 8.6% | 2.7% |

**What this doesn't show.** Few jobs, few runs, one person's Mac, practice pages instead of the messy web, and mostly computer voices for the made-up requests. Reports from real use record which model did each job and what it took, and this page should change when they say so.
