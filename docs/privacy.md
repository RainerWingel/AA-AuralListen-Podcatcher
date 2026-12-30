---
title: Privacy Policy – AA-AuralListen Podcatcher
permalink: /privacy/
---

# Privacy Policy

[Deutsche Fassung](../datenschutz/) · This is a translation; in case of doubt, the German version prevails.

**App:** AA-AuralListen Podcatcher (Android, package name `io.github.rainerwingel.aurallisten`)
**Developer:** Artem A. · Contact: via the
[issues of the GitHub project](https://github.com/RainerWingel/AA-AuralListen-Podcatcher/issues)
**Last updated:** December 30, 2026

## In short

The app collects **no** personal data. There is no user account, no advertising, no tracking, no analytics or crash
reports and no server of the developer. Everything you create in the app stays on your device.

## What the app stores on your device

- Subscribed podcasts and your tags for them, episode lists, listening positions, playlists, bookmarks, the playback history (the last 100
  episodes played to the end, can be cleared in the options) and settings – in a database in the
  app's private storage.
- Downloaded episodes and cached cover images – also in the app's private storage.
- Names, roles, photo and web addresses of hosts and guests, if the podcast lists them in its feed (Podcasting 2.0
  element `podcast:person`) – they come from the podcast provider, not from you, and are kept in the same database;
  their photos in the cover cache.
- Time, duration and result of the latest 40 background searches, if you have switched them on.
- A small error log (at most 256 KB) with technical error messages of the app, e.g. when a feed could not be loaded –
  it may contain feed addresses too. It is never transmitted automatically.

The app does not take part in the automatic Android/Google backup. This data only leaves the device when **you**
trigger it: when you move to a new phone (transfer by cable or Wi-Fi, e.g. Samsung Smart Switch), the database and the
downloaded episodes are copied directly to the new device, not through a cloud service; when you create a backup or an OPML export, or save the error log (Options → Info), you save the
file to a place of your choice (e.g. the Downloads folder or a cloud storage). Uninstalling the app or "Clear data" in
the Android settings removes everything.

## Which internet connections the app makes

The app connects **directly** to the following – never through a server of the developer:

- **Servers of the podcast providers**, to load feeds, episodes, cover images and chapters. Which servers these are is
  determined by your subscriptions. Feeds are fetched when you open the app; if you switch on "Background search" in the
  options (off by default), also at regular intervals while the app is closed.
- **Servers with photos of people:** If a podcast lists hosts or guests with a photo, the app loads these photos when you
  open the description of an episode. They are often on other servers than the feed (e.g. a website of the person);
  which ones is determined by the podcast provider. Tapping a person opens their page in the browser.
- **Apple iTunes Search API** and **fyyd.de**, when you search for podcasts. Your search term is transmitted.
- **Apple** (chart of popular podcasts, `rss.applemarketingtools.com` and the iTunes lookup) and **fyyd.de** (newly added
  podcasts), when you tap "Popular" or "New" in the search. No search term and nothing about you is transmitted, only the
  request for the list.

As with any request on the internet, these servers see technically necessary information, in particular your
**IP address**, the time and the app's identifier (user agent "AA-AuralListen/version"). The respective operators are
responsible for the processing there; their privacy policies apply, e.g.
[Apple](https://www.apple.com/legal/privacy/) and [fyyd](https://fyyd.de/datenschutz).

The links on the app's info page (privacy policy, source code on GitHub) only open your browser; the app itself
transmits nothing. GitHub's privacy statement applies on GitHub.

Some podcast providers still deliver files over unencrypted `http://`. The app loads them anyway so that these
podcasts work; such transfers are then not encrypted.

The app color "Match wallpaper" reads the colors of your wallpaper from the Android system. This happens only on the
device; nothing is transmitted.

With **Android Auto**, the app passes titles, podcast names, listening progress and cached cover images of your
episodes, playlists and subscriptions to the Android Auto app on your phone so they can be shown in the car. This
happens on the device; the app itself transmits nothing to the internet. Voice commands ("Hey Google, play …") are
recognized by Google; the app only receives the recognized text and uses it to search your playlists and subscriptions
on the device. Google is responsible for Android Auto and speech recognition; the
[Google Privacy Policy](https://policies.google.com/privacy) applies.

## Permissions

- **Internet / network state** – load feeds and episodes; check "Wi-Fi only" for downloads.
- **Foreground service for media playback, wake lock** – playback in the background and with the screen off.
- **Start after reboot** – continue unfinished downloads and, if switched on, the background search after the
  device restarts.
- **Notifications** – only if you switch on "Notify about new episodes" (off by default); the app asks for it only then.
  The notification with podcast and episode titles is created on the device, without any push service.

Without any extra permission, the app checks while starting playback whether the phone is connected to Android Auto –
only so that the auto sleep timer does not start in the car. This information is neither stored nor passed on.

Also without any extra permission, the app reads the motion sensor (acceleration) – only while a sleep timer runs and an
episode plays – to notice a shake, which extends the timer. This can be switched off in the options. The readings are
evaluated at once and neither stored nor passed on.

The app does not read contacts, location, photos or any other files. Files (backup, OPML) are only opened or saved
when you select them yourself in the Android file dialog.

## Children

The app is not specifically aimed at children and does not collect data from them either.

## Your rights

Since the developer does not receive, store or process any personal data from you, there is nothing to disclose,
correct or delete on the developer's side. Your rights under the GDPR towards the operators named above (podcast
providers, Apple, fyyd) are governed by their privacy policies.

## Changes

If the app's behavior regarding privacy changes, this page will be updated; the date at the top shows the current
version.
