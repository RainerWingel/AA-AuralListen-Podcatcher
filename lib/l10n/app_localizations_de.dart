// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'AA-AuralListen Podcatcher';

  @override
  String get navHome => 'Start';

  @override
  String get navSubscriptions => 'Abos';

  @override
  String get navPlaylists => 'Playlists';

  @override
  String get navDownloads => 'Downloads';

  @override
  String get navSettings => 'Optionen';

  @override
  String get carNew => 'Neu';

  @override
  String carNotFound(String query) {
    return 'Nichts gefunden für „$query“';
  }

  @override
  String get carNothingToPlay =>
      'Noch nichts gehört – bitte eine Folge auswählen';

  @override
  String get placeholderComingSoon => 'Kommt bald';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get loadError => 'Fehler beim Laden';

  @override
  String get homeEmpty => 'Noch keine Folgen';

  @override
  String get homeEmptyHint => 'Abonniere Podcasts im Tab „Abos“.';

  @override
  String get subscriptionsEmpty => 'Noch keine Abos';

  @override
  String get subscriptionsEmptyHint =>
      'Füge deinen ersten Podcast per RSS-URL hinzu.';

  @override
  String get addFeedAction => 'Per RSS-URL hinzufügen';

  @override
  String get addFeedTitle => 'Podcast hinzufügen';

  @override
  String get addFeedLabel => 'RSS-URL';

  @override
  String get addFeedHint => 'https://beispiel.de/feed.xml';

  @override
  String get addFeedSubmit => 'Hinzufügen';

  @override
  String get subscribeErrorInvalidUrl => 'Das ist keine gültige Adresse.';

  @override
  String get subscribeErrorAlreadySubscribed =>
      'Diesen Podcast hast du schon abonniert.';

  @override
  String get subscribeErrorNetwork =>
      'Der Feed konnte nicht geladen werden. Bitte Adresse und Internetverbindung prüfen.';

  @override
  String get subscribeErrorNotAFeed =>
      'Unter dieser Adresse liegt kein Podcast-Feed.';

  @override
  String refreshFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Feeds konnten nicht aktualisiert werden.',
      one: '1 Feed konnte nicht aktualisiert werden.',
    );
    return '$_temp0';
  }

  @override
  String get podcastNotFound => 'Podcast nicht gefunden';

  @override
  String get podcastRefreshError => 'Letzte Aktualisierung fehlgeschlagen';

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
      zero: 'Keine Folgen',
    );
    return '$_temp0';
  }

  @override
  String get episodeNew => 'Neu';

  @override
  String get episodePlayed => 'Gespielt';

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get unsubscribe => 'Deabonnieren';

  @override
  String get unsubscribeConfirmTitle => 'Deabonnieren?';

  @override
  String unsubscribeConfirmBody(String title) {
    return '„$title“ und alle Folgen werden aus der App entfernt.';
  }

  @override
  String get search => 'Suchen';

  @override
  String get searchHint => 'Podcast suchen';

  @override
  String get searchStart => 'Suche nach Titel, Thema oder Autor';

  @override
  String get searchStartHint => 'Durchsucht Apple Podcasts und fyyd.de';

  @override
  String get searchPopular => 'Beliebt';

  @override
  String get searchNew => 'Neuheiten';

  @override
  String get subsSearchHint => 'In Abos suchen';

  @override
  String get subsSearchClose => 'Suche schließen';

  @override
  String get searchClear => 'Eingabe löschen';

  @override
  String get subsSearchPodcasts => 'Podcasts';

  @override
  String get subsSearchEpisodes => 'Folgen';

  @override
  String get subsSearchNothing => 'Nichts gefunden in deinen Abos';

  @override
  String get subsSearchNothingHint =>
      'Neue Podcasts findest du über die Suche auf „Start“.';

  @override
  String get searchNoResults => 'Keine Podcasts gefunden';

  @override
  String get searchFailed =>
      'Suche fehlgeschlagen. Bitte Internetverbindung prüfen.';

  @override
  String searchPartialFailure(String names) {
    return '$names nicht erreichbar – Ergebnisse unvollständig';
  }

  @override
  String get subscribed => 'Abonniert';

  @override
  String get subscribeAction => 'Abonnieren';

  @override
  String subscribedSnack(String title) {
    return '„$title“ abonniert';
  }

  @override
  String get open => 'Öffnen';

  @override
  String get ok => 'OK';

  @override
  String get settingsSectionSubscriptions => 'Abos';

  @override
  String get opmlImport => 'OPML-Datei importieren';

  @override
  String get opmlImportSubtitle => 'Abos aus einer anderen App übernehmen';

  @override
  String get opmlInvalid => 'Die Datei ist keine gültige OPML-Datei.';

  @override
  String get opmlTooLarge => 'Die Datei ist zu groß.';

  @override
  String get opmlEmpty => 'In der Datei wurden keine Podcasts gefunden.';

  @override
  String get opmlImportFailed =>
      'Der Import ist fehlgeschlagen. Bitte erneut versuchen.';

  @override
  String get opmlConfirmTitle => 'Abos importieren?';

  @override
  String opmlConfirmBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Podcasts gefunden.',
      one: '1 Podcast gefunden.',
    );
    return '$_temp0 Bereits vorhandene Abos werden übersprungen.';
  }

  @override
  String get opmlImportAction => 'Importieren';

  @override
  String opmlProgress(int done, int total) {
    return 'Importiere $done von $total …';
  }

  @override
  String get opmlResultTitle => 'Import abgeschlossen';

  @override
  String opmlResultBody(int added, int already, int failed) {
    return 'Neu: $added\nBereits vorhanden: $already\nFehlgeschlagen: $failed';
  }

  @override
  String get opmlResultFailedList => 'Nicht importiert:';

  @override
  String get playerPlay => 'Abspielen';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerRewind => '15 Sekunden zurück';

  @override
  String get playerForward => '30 Sekunden vor';

  @override
  String get playerClose => 'Player schließen';

  @override
  String get playerOpen => 'Player öffnen';

  @override
  String get nowPlaying => 'Läuft gerade';

  @override
  String get boostTitle => 'Lautstärke-Boost';

  @override
  String get speedTitle => 'Abspielgeschwindigkeit';

  @override
  String speedOff(String value) {
    return 'Aus ($value)';
  }

  @override
  String get speedNormal => 'Aus';

  @override
  String speedButton(String value) {
    return 'Tempo: $value';
  }

  @override
  String get boostOff => 'Aus';

  @override
  String boostValue(int db) {
    return '+$db dB';
  }

  @override
  String boostButton(String value) {
    return 'Boost: $value';
  }

  @override
  String get speedCustom => 'Eigenes Tempo…';

  @override
  String speedCustomRange(String min, String max) {
    return '$min bis $max';
  }

  @override
  String speedCustomKept(int count) {
    return 'Die letzten $count eigenen Werte bleiben gespeichert.';
  }

  @override
  String get speedPerPodcast => 'Nur für diesen Podcast';

  @override
  String get speedPerPodcastHint =>
      'Sonst gilt das Tempo für alle Podcasts ohne eigene Einstellung.';

  @override
  String get boostPerPodcast => 'Nur für diesen Podcast';

  @override
  String get boostPerPodcastHint =>
      'Sonst gilt der Wert für alle Podcasts ohne eigene Einstellung.';

  @override
  String get markPlayed => 'Als gespielt markieren';

  @override
  String get markUnplayed => 'Als ungespielt markieren';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get download => 'Herunterladen';

  @override
  String get episodeNumberingSeasons =>
      'Staffel-Podcast: Es gelten die Nummern aus dem Feed, je Staffel (z. B. „S2·5“). Eine eigene Zählung ist hier nicht möglich.';

  @override
  String get episodeNumberOffsetSeasons =>
      'Bei Staffel-Podcasts nicht möglich.';

  @override
  String get seasonAll => 'Alle';

  @override
  String seasonLabel(int season) {
    return 'Staffel $season';
  }

  @override
  String get podcastWebsite => 'Website';

  @override
  String get podcastSupport => 'Unterstützen';

  @override
  String get playlistContinueOffer =>
      'Antippen: am Ende mit der nächsten Folge dieser Playlist weitermachen';

  @override
  String get downloadCancel => 'Download abbrechen';

  @override
  String get downloadDelete => 'Download löschen';

  @override
  String get downloadRetry => 'Erneut herunterladen';

  @override
  String get downloadDone => 'Heruntergeladen';

  @override
  String get episodeInPlaylist => 'In einer Playlist';

  @override
  String get episodeVideo => 'Video-Folge';

  @override
  String get videoFullscreen => 'Vollbild';

  @override
  String get videoExitFullscreen => 'Vollbild beenden';

  @override
  String get videoPicture => 'Bild bei Video-Folgen';

  @override
  String get videoPictureHint =>
      'Aus: nur Ton, spart Akku. Beim Streamen wird das Bild trotzdem mitgeladen.';

  @override
  String get videoPip => 'Bild im Bild';

  @override
  String get videoPipHint =>
      'Beim Verlassen der App läuft das Video in einem kleinen Fenster weiter.';

  @override
  String get videoDownloadTitle => 'Video-Folge herunterladen?';

  @override
  String videoDownloadSize(String size) {
    return 'Video-Folgen sind groß – diese hat ca. $size.';
  }

  @override
  String get videoDownloadLarge => 'Video-Folgen sind meist sehr groß.';

  @override
  String get videoDownloadNow => 'Sofort laden';

  @override
  String get playlistDownloadAllVideoWifi =>
      'Video-Folgen werden nur über WLAN geladen.';

  @override
  String get downloadFailed => 'Download fehlgeschlagen';

  @override
  String get downloadQueued => 'Wartet …';

  @override
  String get downloadWifiWaiting => 'Wartet auf WLAN …';

  @override
  String get downloadNowMobile => 'Jetzt über Mobilfunk laden';

  @override
  String downloadDeleteConfirm(String title) {
    return '„$title“ vom Gerät löschen? Die Folge bleibt in der App und kann weiter gestreamt werden.';
  }

  @override
  String get detailsEpisode => 'Folge';

  @override
  String get detailsAuthor => 'Autor';

  @override
  String get detailsPublished => 'Erschienen';

  @override
  String get detailsDuration => 'Länge';

  @override
  String get detailsSize => 'Größe';

  @override
  String get detailsDownloadedAt => 'Heruntergeladen';

  @override
  String get detailsStatus => 'Download';

  @override
  String get detailsListening => 'Hörstand';

  @override
  String detailsInProgress(String position) {
    return 'Angefangen bei $position';
  }

  @override
  String detailsPlayedAt(String date) {
    return 'Gespielt am $date';
  }

  @override
  String get downloadsEmpty => 'Keine Downloads';

  @override
  String get downloadsEmptyHint =>
      'Folge lange drücken → „Herunterladen“, oder Auto-Download in den Podcast-Einstellungen aktivieren.';

  @override
  String downloadsUsage(String used, String limit) {
    return '$used von $limit belegt';
  }

  @override
  String get cleanUpNow => 'Jetzt aufräumen';

  @override
  String cleanUpResult(String freed) {
    return '$freed freigegeben';
  }

  @override
  String get cleanUpNothing => 'Alles aufgeräumt – nichts zu löschen.';

  @override
  String get podcastSettings => 'Podcast-Einstellungen';

  @override
  String get autoDownload => 'Automatisch herunterladen';

  @override
  String get autoDownloadOff => 'Aus';

  @override
  String get autoDownloadWifi => 'Nur WLAN';

  @override
  String get autoDownloadAlways => 'Immer';

  @override
  String get autoDownloadMax => 'Anzahl ungespielter Folgen auf dem Gerät';

  @override
  String get autoDownloadMaxHint =>
      'Neue Folgen werden nachgeladen, bis so viele ungespielte heruntergeladen sind. Gelöscht wird dabei nichts.';

  @override
  String get autoDownloadPlaylist => 'Neue Folgen zur Playlist hinzufügen';

  @override
  String get autoDownloadPlaylistNone => 'Keine';

  @override
  String get autoDownloadPlaylistHint =>
      'Jede neue Folge kommt sofort in die Playlist. Solange sie nicht heruntergeladen ist, wird sie gestreamt. Auch von Hand heruntergeladene Folgen kommen in die Playlist. Wurde die Playlist gelöscht, legt die App sie beim nächsten Mal wieder an.';

  @override
  String get episodeCounter => 'Folgennummer am Cover';

  @override
  String get episodeCounterHint =>
      'Schmaler Streifen am linken Rand der Cover in den Folgenlisten.';

  @override
  String get episodeNumbering => 'Nummerierung';

  @override
  String get episodeNumberingFeed => 'Feed-Nummern';

  @override
  String get episodeNumberingOwn => 'Eigene Zählung';

  @override
  String get episodeNumberOffset => 'Versatz der Zählung';

  @override
  String get episodeNumberOffsetHint =>
      'Wird zur Zählung ab der ältesten Folge addiert – z. B. −1, damit sie die 0 bekommt.';

  @override
  String get episodeNumberOffsetFeed =>
      'Der Versatz gilt nur für die eigene Zählung.';

  @override
  String get episodeNumberDecrease => 'Verringern';

  @override
  String get episodeNumberIncrease => 'Erhöhen';

  @override
  String get autoDeletePlayed => 'Gespielte Folgen löschen';

  @override
  String get autoDeletePlayedHint =>
      '96 Stunden nachdem eine Folge zu Ende gespielt wurde';

  @override
  String get skipIntroOutro => 'Intro und Outro überspringen';

  @override
  String get skipIntroOutroHint =>
      'Folgen starten von Anfang an hinter dem Intro; am Outro gelten sie als zu Ende gehört und die Playlist geht weiter. Nicht bei Folgen, die kaum länger sind.';

  @override
  String get skipIntro => 'Intro überspringen';

  @override
  String get skipOutro => 'Outro überspringen';

  @override
  String get skipOff => 'Aus';

  @override
  String skipSeconds(int seconds) {
    return '$seconds Sekunden';
  }

  @override
  String get skipCustom => 'Eigene Zeit…';

  @override
  String skipCustomRange(int min, int max) {
    return '$min bis $max Sekunden';
  }

  @override
  String get settingsSectionDownloads => 'Downloads';

  @override
  String get downloadLimit => 'Speicherlimit für Downloads';

  @override
  String get downloadLimitHint =>
      'Ist das Limit erreicht, werden zuerst gespielte Folgen gelöscht. Ungespielte werden nie automatisch gelöscht – es wird nur nichts Neues mehr geladen.';

  @override
  String get playlistNew => 'Neue Playlist';

  @override
  String get playlistName => 'Name';

  @override
  String get playlistNameTaken =>
      'Eine Playlist mit diesem Namen gibt es schon.';

  @override
  String ratingStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Sterne',
      one: '1 Stern',
    );
    return '$_temp0';
  }

  @override
  String get ratingRemove => 'Bewertung entfernen';

  @override
  String get subsProvisional => 'Vorläufig';

  @override
  String get podcastAdd => 'Hinzufügen';

  @override
  String get podcastInAbos => 'Schon in deinen Abos';

  @override
  String addedProvisionalSnack(String title) {
    return '„$title“ vorläufig hinzugefügt';
  }

  @override
  String get podcastRemove => 'Entfernen';

  @override
  String get podcastRemoveConfirmTitle => 'Podcast entfernen?';

  @override
  String playlistActivated(String name) {
    return 'Playlist „$name“ ist aktiviert';
  }

  @override
  String get playlistOpen => 'Playlist öffnen';

  @override
  String get finishedRemoval => 'Fertige Folgen aus Playlist entfernen';

  @override
  String get finishedRemovalHint =>
      'Gilt für bis zum Ende gehörte Folgen und für „Als gespielt markieren“ (auch „Alle“ und „bis …“).';

  @override
  String get finishedRemovalNow => 'Sofort';

  @override
  String get finishedRemovalAfter5Minutes => 'Nach 5 Minuten';

  @override
  String get finishedRemovalNever => 'Nie';

  @override
  String get autoMarkNewPlayed => 'Neue automatisch als gespielt markieren';

  @override
  String chapterProgress(int percent) {
    return '$percent %';
  }

  @override
  String averageEpisodeLength(String duration) {
    return 'Ø $duration pro Folge';
  }

  @override
  String get averageEpisodeLengthUnknown => 'Durchschnittliche Länge unbekannt';

  @override
  String get episodeHot => 'Beliebt: diesen Podcast hörst du fast immer';

  @override
  String get playlistColor => 'Farbe…';

  @override
  String get playlistColorNone => 'Keine Farbe';

  @override
  String get colorRed => 'Rot';

  @override
  String get colorOrange => 'Orange';

  @override
  String get colorYellow => 'Gelb';

  @override
  String get colorGreen => 'Grün';

  @override
  String get colorBlue => 'Blau';

  @override
  String get colorIndigo => 'Indigo';

  @override
  String get colorViolet => 'Violett';

  @override
  String get appColor => 'App-Farbe';

  @override
  String get appColorWallpaper => 'Wie Hintergrundbild';

  @override
  String get colorPink => 'Pink';

  @override
  String get colorPurple => 'Lila';

  @override
  String get colorTeal => 'Petrol';

  @override
  String get colorBrown => 'Braun';

  @override
  String get playlistRename => 'Umbenennen';

  @override
  String get playlistDelete => 'Playlist löschen';

  @override
  String playlistDeleteConfirm(String name) {
    return '„$name“ löschen? Die Folgen selbst bleiben erhalten.';
  }

  @override
  String get delete => 'Löschen';

  @override
  String get save => 'Speichern';

  @override
  String get create => 'Anlegen';

  @override
  String get playlistsEmpty => 'Keine Playlists';

  @override
  String get playlistEmpty => 'Diese Playlist ist leer';

  @override
  String get playlistEmptyHint =>
      'Folge lange drücken → „Zu Playlist hinzufügen…“';

  @override
  String playlistSummary(int count, String duration) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
      zero: 'Leer',
    );
    return '$_temp0$duration';
  }

  @override
  String get addToPlaylist => 'Zu Playlist hinzufügen…';

  @override
  String get playNext => 'Als Nächstes spielen';

  @override
  String playNextHint(String playlist) {
    return 'Direkt nach der laufenden Folge in „$playlist“';
  }

  @override
  String playNextDone(String playlist) {
    return 'Folgt als Nächstes in „$playlist“.';
  }

  @override
  String appendToPlaylist(String playlist) {
    return 'Ans Ende der Playlist „$playlist“ anfügen';
  }

  @override
  String appendToPlaylistDone(String playlist) {
    return 'Ans Ende von „$playlist“ angefügt.';
  }

  @override
  String get episodeDescription => 'Beschreibung';

  @override
  String get personRoleHost => 'Moderation';

  @override
  String get personRoleCohost => 'Co-Moderation';

  @override
  String get personRoleGuest => 'Gast';

  @override
  String episodeNumberLabel(String number) {
    return 'Folge $number';
  }

  @override
  String get episodeNoDescription =>
      'Für diese Folge gibt es keine Beschreibung.';

  @override
  String addedToPlaylist(String name) {
    return 'Zu „$name“ hinzugefügt';
  }

  @override
  String alreadyInPlaylist(String name) {
    return 'Schon in „$name“';
  }

  @override
  String get removedFromPlaylist => 'Aus der Playlist entfernt';

  @override
  String get removeFromPlaylistTitle => 'Aus Playlist entfernen?';

  @override
  String removeFromPlaylistBody(String name) {
    return 'Die Folge ist schon in „$name“. Möchtest du sie daraus entfernen?';
  }

  @override
  String get removeFromPlaylistAction => 'Entfernen';

  @override
  String removedFromNamedPlaylist(String name) {
    return 'Aus „$name“ entfernt';
  }

  @override
  String get undo => 'Rückgängig';

  @override
  String get playerNext => 'Nächste Folge';

  @override
  String get playerPrevious => 'Vorherige Folge';

  @override
  String playingFromPlaylist(String name) {
    return 'Aus Playlist „$name“';
  }

  @override
  String get dragToReorder => 'Zum Verschieben ziehen';

  @override
  String get autoDownloadThemes => 'Themen für Auto-Download und Playlist';

  @override
  String get autoDownloadThemesHint =>
      'Nur angehakte Themen werden automatisch geladen bzw. in die Playlist gelegt. Neue Themen erst, wenn du sie hier anhakst.';

  @override
  String themeSubtitle(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 · zuletzt $date';
  }

  @override
  String get selectAll => 'Alle';

  @override
  String get selectNone => 'Keine';

  @override
  String get chapters => 'Kapitel';

  @override
  String chaptersCount(int count) {
    return 'Kapitel ($count)';
  }

  @override
  String chapterCurrent(int index, int count, String title) {
    return 'Kapitel $index/$count: $title';
  }

  @override
  String get descriptionMore => 'Weiterlesen';

  @override
  String get descriptionLess => 'Weniger anzeigen';

  @override
  String get bookmarkAdd => 'Lesezeichen setzen';

  @override
  String bookmarkListHint(int count) {
    return 'Lang drücken: Liste der Lesezeichen ($count)';
  }

  @override
  String get bookmarkNote => 'Notiz (optional)';

  @override
  String bookmarkAdded(String time) {
    return 'Lesezeichen bei $time gesetzt';
  }

  @override
  String get bookmarks => 'Lesezeichen';

  @override
  String bookmarksCount(int count) {
    return 'Lesezeichen ($count)';
  }

  @override
  String get bookmarksEmpty => 'Keine Lesezeichen';

  @override
  String get history => 'Abspielverlauf';

  @override
  String get historySubtitle => 'Die letzten 100 zu Ende gehörten Folgen';

  @override
  String get historyEmpty => 'Noch keine Folge zu Ende gehört';

  @override
  String get historyEmptyHint =>
      'Hier erscheinen Folgen, sobald sie bis zum Ende abgespielt wurden.';

  @override
  String get historyClear => 'Verlauf löschen';

  @override
  String get historyClearConfirm =>
      'Den ganzen Abspielverlauf löschen? Folgen und Hörstände bleiben erhalten.';

  @override
  String get historyClearAction => 'Löschen';

  @override
  String get historyEpisodeGone => 'Diese Folge ist nicht mehr in deinen Abos.';

  @override
  String get bookmarksEmptyHint => 'Im Player auf „Lesezeichen setzen“ tippen.';

  @override
  String refreshProgress(int current, int total, String title) {
    return '$current von $total · $title';
  }

  @override
  String get bookmarkDeleted => 'Lesezeichen gelöscht';

  @override
  String get bookmarkDelete => 'Lesezeichen löschen?';

  @override
  String bookmarkDeleteConfirm(String name) {
    return '„$name“ wirklich löschen?';
  }

  @override
  String get bookmarkEditNote => 'Notiz bearbeiten';

  @override
  String get settingsSectionListening => 'Hören';

  @override
  String get markPlayedUntil => 'Als gespielt markieren bis …';

  @override
  String get markPlayedUntilPick => 'Alle Folgen bis einschließlich';

  @override
  String markPlayedUntilConfirm(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 bis einschließlich $date als gespielt markieren?';
  }

  @override
  String get markPlayedUntilHint =>
      'Sie verlassen die Playlists (wann, steht in den Optionen unter „Fertige Folgen aus Playlist entfernen“); heruntergeladene Folgen werden nach 96 Stunden gelöscht.';

  @override
  String markPlayedUntilNone(String date) {
    return 'Bis $date gibt es keine ungespielten Folgen.';
  }

  @override
  String markPlayedUntilDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 als gespielt markiert';
  }

  @override
  String get markAction => 'Markieren';

  @override
  String get settingsSectionAppearance => 'Darstellung';

  @override
  String get designTitle => 'Design';

  @override
  String get designSubtitle => 'Hell/Dunkel, App-Farbe, Bedienfeld im Player';

  @override
  String get designSectionPanel => 'Bedienfeld im Player';

  @override
  String get designPanelHint =>
      'Der Hintergrund hinter Zeitleiste und Knöpfen im Vollbild-Player. Er folgt Hell/Dunkel und der App-Farbe.';

  @override
  String get designPanelColor => 'Farbe des Bedienfelds';

  @override
  String get designPanelColorApp => 'App-Farbe';

  @override
  String get designPanelColorCover => 'Aus dem Cover';

  @override
  String get designPanelColorHint =>
      '„Aus dem Cover“: Play-Knopf, Regler und Muster nehmen die Hauptfarbe des Covers an. Blasse Cover behalten die App-Farbe.';

  @override
  String get panelDesignPlain => 'Schlicht';

  @override
  String get panelDesignStars => 'Sternenhimmel';

  @override
  String get panelDesignAurora => 'Nordlicht';

  @override
  String get panelDesignWaves => 'Wellen';

  @override
  String get panelDesignFacets => 'Kristall';

  @override
  String get panelDesignCamouflage => 'Camouflage';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get settingsSectionBackup => 'Sicherung';

  @override
  String get opmlExport => 'Abos als OPML exportieren';

  @override
  String get opmlExportSubtitle => 'Für andere Podcast-Apps';

  @override
  String get opmlExported => 'Abos exportiert';

  @override
  String get backupCreate => 'Backup erstellen';

  @override
  String get backupCreateSubtitle =>
      'Abos, Hörstand, Playlists, Lesezeichen, Verlauf, Einstellungen – ohne Audiodateien';

  @override
  String get backupCreated => 'Backup gespeichert';

  @override
  String get backupRestore => 'Backup wiederherstellen';

  @override
  String get backupRestoreSubtitle => 'Ersetzt alle aktuellen Daten';

  @override
  String get backupInvalid => 'Die Datei ist kein gültiges Backup dieser App.';

  @override
  String get backupTooNew => 'Das Backup stammt aus einer neueren App-Version.';

  @override
  String get backupConfirmTitle => 'Backup wiederherstellen?';

  @override
  String backupConfirmBody(
    String date,
    int podcasts,
    int episodes,
    int playlists,
    int bookmarks,
  ) {
    return 'Backup vom $date:\n$podcasts Abos · $episodes Folgen · $playlists Playlists · $bookmarks Lesezeichen\n\nAlle aktuellen Daten werden ersetzt. Heruntergeladene Folgen werden gelöscht.';
  }

  @override
  String get backupRestoreAction => 'Wiederherstellen';

  @override
  String get backupRestored => 'Backup wiederhergestellt';

  @override
  String get backupRestoreFailed =>
      'Wiederherstellen fehlgeschlagen. Die bisherigen Daten sind unverändert.';

  @override
  String get saveFailed => 'Speichern fehlgeschlagen';

  @override
  String get feedUrl => 'Feed-Adresse';

  @override
  String get feedUrlChange => 'Feed-Adresse ändern';

  @override
  String get feedUrlChangeHint =>
      'Nur nötig, wenn der Podcast umgezogen ist und die alte Adresse nicht mehr funktioniert. Hörstand und Downloads bleiben erhalten.';

  @override
  String get feedUrlChangeSubmit => 'Übernehmen';

  @override
  String get feedUrlChanged => 'Feed-Adresse geändert.';

  @override
  String get feedUrlTaken => 'Diese Adresse gehört schon zu einem anderen Abo.';

  @override
  String feedsMoved(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Podcasts sind umgezogen ($names) – die Adressen wurden aktualisiert.',
      one: 'Podcast „$names“ ist umgezogen – die Adresse wurde aktualisiert.',
    );
    return '$_temp0';
  }

  @override
  String get chapterSkip => 'Skip';

  @override
  String get chapterSkipHint =>
      'Kapitel beim Abspielen überspringen (gilt bis zum Neustart der App)';

  @override
  String get backgroundPlayback => 'Hintergrund-Wiedergabe';

  @override
  String get backgroundPlaybackUnrestricted =>
      'Akku: Nicht eingeschränkt ✓ – tippen für die App-Einstellungen';

  @override
  String get backgroundPlaybackRestricted =>
      'Akku-Optimierung aktiv: Android kann die Wiedergabe bei ausgeschaltetem Bildschirm beenden. Tippen öffnet die App-Einstellungen → Akku → „Nicht eingeschränkt“.';

  @override
  String unplayedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ungespielte Folgen',
      one: '1 ungespielte Folge',
    );
    return '$_temp0';
  }

  @override
  String get playbackLoadFailed =>
      'Die Folge konnte nicht geladen werden. Bitte Internetverbindung prüfen.';

  @override
  String get playbackSkippedOffline =>
      'Keine Verbindung – weiter mit der nächsten heruntergeladenen Folge.';

  @override
  String get playbackStalled =>
      'Die Wiedergabe hing und wurde angehalten. Position ist gespeichert – bitte Verbindung prüfen.';

  @override
  String get sleepTimer => 'Sleep-Timer';

  @override
  String get sleepTimerOff => 'Aus';

  @override
  String sleepTimerMinutes(int minutes) {
    return '$minutes Minuten';
  }

  @override
  String get sleepTimerEpisodeEnd => 'Bis Ende der Folge';

  @override
  String get sleepTimerEpisodeEndShort => 'Bis Folgenende';

  @override
  String sleepTimerLeft(String time) {
    return 'noch $time';
  }

  @override
  String sleepTimerInfoLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes Minuten',
      one: '1 Minute',
    );
    return 'Sleep-Timer: noch $_temp0';
  }

  @override
  String get sleepTimerInfoEpisodeEnd => 'Sleep-Timer: bis Ende der Folge';

  @override
  String get sleepTimerInfoOff => 'Sleep-Timer ist aus';

  @override
  String get sleepTimerChapterEnd => 'Bis Ende des Kapitels';

  @override
  String get sleepTimerChapterEndShort => 'Bis Kapitelende';

  @override
  String get sleepTimerInfoChapterEnd => 'Sleep-Timer: bis Ende des Kapitels';

  @override
  String get sleepTimerExtended => 'Sleep-Timer verlängert';

  @override
  String get sleepShake => 'Schütteln verlängert den Sleep-Timer';

  @override
  String get sleepShakeHint =>
      'Läuft ein Sleep-Timer, startet kurzes Schütteln des Handys die Zeit neu – bei „Bis Ende des Kapitels“ ein Kapitel mehr.';

  @override
  String get playbackBrokenDownload =>
      'Der Download war beschädigt und wurde gelöscht. Die Folge wird jetzt gestreamt.';

  @override
  String get playbackEpisodeGone =>
      'Diese Folge ist beim Anbieter nicht mehr verfügbar.';

  @override
  String get playbackUnsupported =>
      'Diese Folge liegt in einem Format vor, das nicht abgespielt werden kann.';

  @override
  String get playbackStreamChanged =>
      'Die Folge kam beim Neuladen anders an (z. B. andere Werbung) – die Stelle kann abweichen. Heruntergeladen passiert das nicht.';

  @override
  String get playbackStreamVaries =>
      'Dieser Podcast fügt beim Streamen wechselnde Werbung ein – Fortsetzen kann ungenau sein. Tipp: Folge herunterladen.';

  @override
  String get playNewEpisodes => 'Alle neuen Episoden spielen';

  @override
  String playNewEpisodesHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen aus den letzten 96 Stunden',
      one: '1 Folge aus den letzten 96 Stunden',
      zero: 'Keine neuen Folgen in den letzten 96 Stunden',
    );
    return '$_temp0';
  }

  @override
  String get playUnplayedEpisodes => 'Alle ungespielten Episoden spielen';

  @override
  String get addNewEpisodesToPlaylist => 'Alle neuen Episoden in Playlist';

  @override
  String get addUnplayedSinceToPlaylist =>
      'Ungespielte Episoden seit … in Playlist';

  @override
  String get addUnplayedEpisodesToPlaylist =>
      'Alle ungespielten Episoden in Playlist';

  @override
  String get podcastMenuPlayNew => 'Alle neuen Episoden abspielen';

  @override
  String get podcastMenuPlaySince => 'Ungespielte Episoden seit … abspielen';

  @override
  String get podcastMenuPlayUnplayed => 'Alle ungespielten Episoden abspielen';

  @override
  String get noUnplayedEpisodes => 'Keine ungespielten Folgen.';

  @override
  String episodesAddedNoPlay(int count, String playlist) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen zu „$playlist“ hinzugefügt.',
      one: '1 Folge zu „$playlist“ hinzugefügt.',
      zero: 'Alle Folgen waren schon in „$playlist“.',
    );
    return '$_temp0';
  }

  @override
  String episodesAddedToPlaylist(int count, String playlist) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen zu „$playlist“ hinzugefügt.',
      one: '1 Folge zu „$playlist“ hinzugefügt.',
      zero: 'Alle Folgen waren schon in „$playlist“ – Wiedergabe startet.',
    );
    return '$_temp0';
  }

  @override
  String get sleepTimerCustom => 'Eigene Zeit…';

  @override
  String sleepTimerCustomSet(int minutes) {
    return 'Eigene Zeit: $minutes Minuten';
  }

  @override
  String get sleepTimerCustomLabel => 'Minuten';

  @override
  String sleepTimerCustomRange(int min, int max) {
    return '$min bis $max Minuten';
  }

  @override
  String get sleepTimerStart => 'Starten';

  @override
  String get playUnplayedSince => 'Ungespielte Episoden seit … spielen';

  @override
  String get playUnplayedSinceHint => 'Datum wählen';

  @override
  String get playUnplayedSincePick => 'Ungespielte Folgen seit';

  @override
  String playUnplayedSinceNone(String date) {
    return 'Keine ungespielten Folgen seit dem $date.';
  }

  @override
  String get markUnplayedSince => 'Als ungespielt markieren seit …';

  @override
  String get markUnplayedSincePick =>
      'Alle gespielten Folgen seit einschließlich';

  @override
  String markUnplayedSinceConfirm(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gespielte Folgen',
      one: '1 gespielte Folge',
    );
    return '$_temp0 seit einschließlich $date als ungespielt markieren?';
  }

  @override
  String get markUnplayedSinceHint =>
      'Sie beginnen wieder von vorn und werden nicht mehr automatisch gelöscht. Angefangene Folgen bleiben, wie sie sind.';

  @override
  String markUnplayedSinceNone(String date) {
    return 'Seit dem $date gibt es keine gespielten Folgen.';
  }

  @override
  String markUnplayedSinceDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 als ungespielt markiert';
  }

  @override
  String get markAllPlayed => 'Alle als gespielt markieren';

  @override
  String get markAllUnplayed => 'Alle als ungespielt markieren';

  @override
  String markAllPlayedConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 als gespielt markieren?';
  }

  @override
  String markAllUnplayedConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gespielte Folgen',
      one: '1 gespielte Folge',
    );
    return '$_temp0 als ungespielt markieren?';
  }

  @override
  String get playlistSortDateAscending => 'Aufsteigend nach Datum sortieren';

  @override
  String get playlistSortDateDescending => 'Absteigend nach Datum sortieren';

  @override
  String get playlistSortNameAscending => 'Aufsteigend nach Namen sortieren';

  @override
  String playlistSortedDateAscending(String name) {
    return '„$name“ nach Datum sortiert (älteste zuerst).';
  }

  @override
  String playlistSortedDateDescending(String name) {
    return '„$name“ nach Datum sortiert (neueste zuerst).';
  }

  @override
  String playlistSortedName(String name) {
    return '„$name“ nach Namen sortiert (A–Z).';
  }

  @override
  String get playlistResume => 'Fortsetzen';

  @override
  String get playlistDownloadAll => 'Alles downloaden';

  @override
  String playlistDownloadAllConfirm(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Folgen',
      one: '1 Folge',
    );
    return '$_temp0 aus „$name“ herunterladen?';
  }

  @override
  String playlistDownloadAllSize(String size) {
    return '(ca. $size)';
  }

  @override
  String get playlistDownloadAllHint =>
      'Die Downloads starten sofort, auch über mobile Daten. Schon heruntergeladene Folgen werden übersprungen.';

  @override
  String get playlistDownloadAllNone =>
      'Alle Folgen dieser Playlist sind schon heruntergeladen.';

  @override
  String playlistDownloadAllStarted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Downloads gestartet.',
      one: '1 Download gestartet.',
    );
    return '$_temp0';
  }

  @override
  String get infoTitle => 'Info';

  @override
  String get infoAbout => 'Über die App';

  @override
  String infoVersion(String name, int build) {
    return 'Version $name (Build $build)';
  }

  @override
  String infoVersionShort(String name) {
    return 'Version $name';
  }

  @override
  String infoDeveloper(String name) {
    return 'Entwickelt von $name';
  }

  @override
  String get infoPrivacy => 'Datenschutzerklärung';

  @override
  String get infoSourceCode => 'Quellcode auf GitHub';

  @override
  String get infoLinkFailed => 'Der Link konnte nicht geöffnet werden.';

  @override
  String get infoErrorLog => 'Fehlerprotokoll speichern';

  @override
  String get infoErrorLogHint =>
      'Nur auf diesem Gerät gespeichert – zum Weitergeben, wenn etwas nicht funktioniert';

  @override
  String get infoErrorLogEmpty => 'Bisher wurden keine Fehler aufgezeichnet.';

  @override
  String get infoSourceCodeHint =>
      'Quellcode, Releases und Möglichkeit zur freiwilligen Unterstützung';

  @override
  String get language => 'Sprache';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languagePortuguese => 'Português';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageItalian => 'Italiano';

  @override
  String get languagePickerWelcome =>
      'Willkommen beim Podcatcher „AA-AuralListen“';

  @override
  String get languagePickerTitle => 'Sprache wählen';

  @override
  String get languagePickerHint =>
      'Du kannst die Sprache später unter Optionen ändern.';

  @override
  String get newLanguageTitle => 'Jetzt auch auf Deutsch';

  @override
  String get newLanguageBody =>
      'AA-AuralListen gibt es jetzt in deiner Sprache. Möchtest du umstellen? Du kannst die Sprache jederzeit unter Optionen → Sprache ändern.';

  @override
  String get newLanguageSwitch => 'Umstellen';

  @override
  String get newLanguageKeep => 'Nicht jetzt';

  @override
  String get notificationChannelPlayback => 'Wiedergabe';

  @override
  String get autoSleepTitle => 'Auto-Sleep-Timer';

  @override
  String get autoSleepModeOff => 'Aus';

  @override
  String get autoSleepModeDaily => 'Ein';

  @override
  String get autoSleepModeWeekdays => 'Nach Wochentag';

  @override
  String get autoSleepIntro =>
      'Drückst du in der App innerhalb des Zeitfensters auf Play, startet der Sleep-Timer automatisch. Ein schon laufender Timer bleibt, wie er ist. Über Android Auto, die Benachrichtigung, den Sperrbildschirm oder Bluetooth-Tasten startet er nie. Schaltest du ihn aus, startet er in dieser Nacht nicht noch einmal.';

  @override
  String get autoSleepDuration => 'Dauer des Timers';

  @override
  String get autoSleepWindow => 'Zeitfenster';

  @override
  String get autoSleepWindowsPerDay => 'Zeitfenster je Wochentag';

  @override
  String autoSleepFrom(String time) {
    return 'Von $time';
  }

  @override
  String autoSleepUntil(String time) {
    return 'Bis $time';
  }

  @override
  String get autoSleepPickStart => 'Beginn';

  @override
  String get autoSleepPickEnd => 'Ende';

  @override
  String get autoSleepSameTimeError =>
      'Beginn und Ende dürfen nicht gleich sein – das Zeitfenster wäre 0 Minuten lang. Die Änderung wurde nicht übernommen.';

  @override
  String get autoSleepMidnightHint =>
      'Ein Zeitfenster über Mitternacht gehört zum Tag, an dem es beginnt: „Freitag 22:00 bis 04:00“ gilt von Freitagabend bis Samstagmorgen 04:00.';

  @override
  String get autoSleepCopyToAll => 'Auf alle Tage übernehmen';

  @override
  String autoSleepCopiedToAll(String day) {
    return 'Zeiten von $day auf alle Tage übernommen';
  }

  @override
  String get autoSleepAllDaysOff =>
      'Alle Tage sind ausgeschaltet – so startet der Auto-Sleep-Timer nie.';

  @override
  String autoSleepStarted(String timer) {
    return 'Sleep-Timer automatisch gestartet: $timer';
  }

  @override
  String durationHours(int hours) {
    return '$hours Std.';
  }

  @override
  String autoSleepSpanSameDay(String length) {
    return 'Länge $length';
  }

  @override
  String autoSleepSpanNextDay(String length) {
    return 'Länge $length, endet am nächsten Tag';
  }

  @override
  String autoSleepOverlapError(String day, String window) {
    return 'Überschneidet sich mit $day ($window). Die Änderung wurde nicht übernommen.';
  }

  @override
  String get backgroundSearch => 'Suche im Hintergrund';

  @override
  String get backgroundSearchOff => 'Aus: neue Folgen nur beim Öffnen der App';

  @override
  String get backgroundSearchOn => 'Im Hintergrund suchen';

  @override
  String get backgroundSearchIntro =>
      'Sucht auch bei geschlossener App nach neuen Folgen. Playlists füllen sich, und Auto-Download lädt die Folgen, wie beim Podcast eingestellt.';

  @override
  String backgroundSearchEvery(int hours) {
    return 'Alle $hours Std.';
  }

  @override
  String get backgroundSearchDelay =>
      'Den genauen Zeitpunkt bestimmt Android: Die Suche kann sich verspäten und wartet, solange der Akku fast leer ist.';

  @override
  String get backgroundSearchWifi => 'Nur im WLAN';

  @override
  String get backgroundSearchWifiHint =>
      'Aus: auch über mobile Daten. Für Downloads gilt weiter die Einstellung des Podcasts.';

  @override
  String get backgroundSearchRestricted =>
      'Akku-Optimierung aktiv: Android kann die Suche stark verzögern. Tippen öffnet die App-Einstellungen → Akku → „Nicht eingeschränkt“.';

  @override
  String get backgroundSearchRuns => 'Letzte Suchen';

  @override
  String get backgroundSearchNoRuns =>
      'Noch keine. Die erste kommt frühestens nach dem eingestellten Abstand.';

  @override
  String backgroundSearchDone(int seconds) {
    return 'Fertig nach $seconds Sek.';
  }

  @override
  String get backgroundSearchFailed => 'Fehlgeschlagen';

  @override
  String get backgroundSearchAborted => 'Abgebrochen';

  @override
  String get backgroundSearchRunning => 'Läuft …';

  @override
  String get notifyNew => 'Neue Folgen melden';

  @override
  String get notifyNewHint =>
      'Stille Benachrichtigung, wenn die Suche im Hintergrund etwas findet. Abgewählte Themen und Folgen, die du in der App schon gesehen hast, zählen nicht.';

  @override
  String get notifyPodcasts => 'Podcasts mit Benachrichtigung';

  @override
  String get notifyAll => 'Alle';

  @override
  String notifySome(int on, int total) {
    return '$on von $total';
  }

  @override
  String get notifyAllPodcasts => 'Alle Podcasts';

  @override
  String get notifyBlocked =>
      'Benachrichtigungen sind in Android ausgeschaltet. Tippen öffnet die Einstellungen.';

  @override
  String get notifyDenied => 'Ohne Erlaubnis von Android geht es nicht.';

  @override
  String get notifySettings => 'Einstellungen';

  @override
  String get notifyChannel => 'Neue Folgen';

  @override
  String notifyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neue Folgen',
      one: '$count neue Folge',
    );
    return '$_temp0';
  }

  @override
  String notifyMore(int count) {
    return '+ $count weitere';
  }

  @override
  String get tags => 'Tags';

  @override
  String get tagsHint =>
      'Frei wählbare Stichwörter. Im Abos-Tab kannst du danach filtern. Ein Tag, den kein Podcast mehr hat, verschwindet.';

  @override
  String get tagNew => 'Neuer Tag…';

  @override
  String get tagName => 'Name des Tags';

  @override
  String get tagRefreshChoose => 'Nur alle … Tage aktualisieren';

  @override
  String tagRefreshEvery(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Alle $days Tage aktualisieren',
      one: 'Einmal am Tag aktualisieren',
    );
    return '$_temp0';
  }

  @override
  String tagRefreshDays(int max) {
    return 'Tage (1 bis $max)';
  }

  @override
  String get tagRefreshHint =>
      'So oft aktualisiert die App diesen Podcast von selbst und beim Herunterziehen. Sofort geht es auf der Podcast-Seite oder im Abos-Tab, wenn nach Tags gefiltert ist.';

  @override
  String get tagFilter => 'Nach Tags filtern';

  @override
  String get tagFilterClear => 'Alle zeigen';

  @override
  String get tagFilterEmpty =>
      'Noch keine Tags. Du vergibst sie in den Podcast-Einstellungen.';

  @override
  String tagFilterActive(int shown, int total) {
    return '$shown von $total Abos';
  }
}
