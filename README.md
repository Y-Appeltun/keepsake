<img src="docs/icon.png" width="96" alt="Keepsake app icon">

# Keepsake: Photo Curator

**Keep the ones that matter.** Keepsake is a Mac app that sorts your photos into albums in Apple's Photos app. It learns what you like to keep, and all of its work happens on your own Mac.

### [Download Keepsake 1.1 for Mac](https://github.com/Y-Appeltun/keepsake/releases/latest/download/Keepsake.dmg)

The download is 2.9 MB. You need a Mac with an Apple chip and macOS 14 or later.

[![The Keepsake demo video, without sound](docs/demo.webp)](https://y-appeltun.github.io/keepsake/)

[Watch the 30-second video with sound](https://y-appeltun.github.io/keepsake/)

## Install it

1. Open `Keepsake.dmg` and drag Keepsake into your Applications folder.
2. Open Keepsake. Your Mac will block it the first time, because the app hasn't been registered with Apple.
3. Open **System Settings**, choose **Privacy & Security**, scroll down and press **Open Anyway**. Your Mac may ask for your password.
4. Press **Use my photos** and allow full access to Photos, so that Keepsake can make albums.

Only do this if you trust where the app came from. All of the code is on this page, and you can also build the app yourself.

## What it does

**It learns what you like.** You say yes or no to at least 50 of your own photos, and Keepsake uses your choices to suggest photos for your albums.

**It sorts one month at a time.** Keepsake finds trips, holidays and busy days, picks the best of photos that look alike, and shows you every choice before anything is added to Photos.

![Checking the suggestions for a month](docs/month-being-checked.png)

**It makes the albums you choose.** Every month gets an album. You can also have albums for events, for the best of each year, for people, and for memes.

![Choosing which albums to make](docs/which-albums.png)

**It finds the best photos of a person.** Keepsake uses the names you've already given to faces in Photos, and looks through every year.

![The best photos of one person through the years](docs/people-one-person.png)

**It makes an album from a word.** Type something like "dog" or "snow", say yes or no to about 24 photos, and Keepsake finds more like them.

**It helps you clean up.** Keepsake suggests photos to delete, such as old screenshots, old receipts and very weak photos. Nothing is deleted until you confirm in Keepsake, and your Mac then asks you once more.

![Photos that Keepsake suggests deleting](docs/suggested-to-delete.png)

## Your privacy

- Keepsake looks at your photos with image recognition that Apple builds into every Mac. It doesn't send your photos to anyone.
- There is no account, and the app contains no code for sending anything over the internet. If a photo is only in your iCloud, Apple's Photos app downloads it to your Mac first.
- What Keepsake learns from you is saved only on your Mac.
- Photos that look like an ID, a medical or bank paper, or a password are kept out of your albums. This check can miss some, so look over your photos before you fill an album.

## How it works

![What happens to your photos. Apple Vision looks at each photo, fixed rules settle the clear cases, a small model scores the others by your taste, and look-alikes and events are grouped. You check the suggestions, and then the photos go into albums, stay in your library or are suggested for deletion. Your changes teach the model for next month.](docs/how-it-works.png)

Apple Vision, which is part of macOS, turns each photo into 768 numbers that describe it. A small model on your Mac compares those numbers with the photos you said yes and no to, and trains in seconds. That's why the download is so small: the large model is already on your Mac.

After each month you check, Keepsake learns from the photos you added and took out. Before it uses what it learned, it tests itself on some of your other choices. If its suggestions got worse, it goes back to what it knew before.

**How accurate is it?** I tested Keepsake on my own family's photos. I had already decided which ones belonged in albums, so I could compare its choices with mine. After learning from 100 of my yes or no choices, Keepsake made the same choice as me for 72% of the photos. Most photos don't belong in an album, so an app that left every photo out would have agreed with me 65% of the time. I've only tested it on one family's photos, so your results may be different.

## What to know before you use it

- It has been tested on one family's library and one Mac so far.
- It reads the names of people from a file that Apple doesn't document. If Apple changes that file, albums for people will stop working, but the rest of the app will still work.

## Build it yourself

You need Apple's Command Line Tools. You don't need Xcode.

```bash
./build.sh
```

The tests use free stock photos and never open your Photos library. The one exception is `Tests/real.sh`, which checks the app on your own library without changing it, and prints only counts.

```bash
Tests/walk.sh light
```

The people and places in the pictures on this page are free stock photos. They're listed in [CREDITS.md](Tests/Stock/CREDITS.md).
