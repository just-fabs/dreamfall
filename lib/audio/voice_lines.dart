// Generiert von tool/make_voice.py, nicht von Hand ändern.
// Quelle: tool/voice_lines.tsv (ux-spec 6.4 / 6.5, Entscheidung D7).
// Platzhalter im Anzeigetext: {K} Kindername, {N} Name des Monsterchens, {B} Begleiter
// (werden nicht gesprochen bzw. als Baustein, siehe ux-spec 6.1).

/// IDs aller Sprechtexte. Die Datei liegt unter `assets/voice/<id>.mp3`,
/// außer bei den IDs in [voiceFileAlias].
abstract final class VoiceLine {
  static const mgRechnenS0 = 'mg_rechnen_s0';
  static const mgRechnenS1 = 'mg_rechnen_s1';
  static const mgRechnenS2 = 'mg_rechnen_s2';
  static const mgRechnenKurz = 'mg_rechnen_kurz';
  static const mgLichterAusS0 = 'mg_lichterAus_s0';
  static const mgLichterAusS1 = 'mg_lichterAus_s1';
  static const mgLichterAusS2 = 'mg_lichterAus_s2';
  static const mgLichterAusKurz = 'mg_lichterAus_kurz';
  static const mgWasKommtS0 = 'mg_wasKommt_s0';
  static const mgWasKommtS1 = 'mg_wasKommt_s1';
  static const mgWasKommtS2 = 'mg_wasKommt_s2';
  static const mgWasKommtKurz = 'mg_wasKommt_kurz';
  static const mgSpieluhrS0 = 'mg_spieluhr_s0';
  static const mgSpieluhrS1 = 'mg_spieluhr_s1';
  static const mgSpieluhrS2 = 'mg_spieluhr_s2';
  static const mgSpieluhrKurz = 'mg_spieluhr_kurz';
  static const mgWortratenS0 = 'mg_wortraten_s0';
  static const mgWortratenS1 = 'mg_wortraten_s1';
  static const mgWortratenS2 = 'mg_wortraten_s2';
  static const mgWortratenKurz = 'mg_wortraten_kurz';
  static const mgCodeKnackerS0 = 'mg_codeKnacker_s0';
  static const mgCodeKnackerS1 = 'mg_codeKnacker_s1';
  static const mgCodeKnackerS2 = 'mg_codeKnacker_s2';
  static const mgCodeKnackerKurz = 'mg_codeKnacker_kurz';
  static const mgSudokuS0 = 'mg_sudoku_s0';
  static const mgSudokuS1 = 'mg_sudoku_s1';
  static const mgSudokuS2 = 'mg_sudoku_s2';
  static const mgSudokuKurz = 'mg_sudoku_kurz';
  static const mgLogikS0 = 'mg_logik_s0';
  static const mgLogikS1 = 'mg_logik_s1';
  static const mgLogikS2 = 'mg_logik_s2';
  static const mgLogikKurz = 'mg_logik_kurz';
  static const profilTitel = 'profil_titel';
  static const profilLeer = 'profil_leer';
  static const sperreHinweis = 'sperre_hinweis';
  static const profilHub = 'profil_hub';
  static const profilHubFertig = 'profil_hub_fertig';
  static const buchTitel = 'buch_titel';
  static const buchFertig = 'buch_fertig';
  static const pauseTitel = 'pause_titel';
  static const uebergabe = 'uebergabe';
  static const setupFigurTitel = 'setup_figur_titel';
  static const setupFigurFehlt = 'setup_figur_fehlt';
  static const setupBegleiterTitel = 'setup_begleiter_titel';
  static const setupBegleiterSchnuffi = 'setup_begleiter_schnuffi';
  static const setupBegleiterBaeri = 'setup_begleiter_baeri';
  static const setupBegleiterRobi = 'setup_begleiter_robi';
  static const intro1a = 'intro_1a';
  static const intro1b = 'intro_1b';
  static const intro2 = 'intro_2';
  static const intro3 = 'intro_3';
  static const taufeTitel = 'taufe_titel';
  static const taufeFehlt = 'taufe_fehlt';
  static const taufeFertig = 'taufe_fertig';
  static const levelStart = 'level_start';
  static const levelNebel = 'level_nebel';
  static const levelTuer = 'level_tuer';
  static const eingeholtHihi = 'eingeholt_hihi';
  static const eingeholt = 'eingeholt';
  static const hilfeKnopf = 'hilfe_knopf';
  static const hilfeKeine = 'hilfe_keine';
  static const atemAnleitung = 'atem_anleitung';
  static const atemPuste = 'atem_puste';
  static const atemZuKurz = 'atem_zu_kurz';
  static const atemNochmal = 'atem_nochmal';
  static const atemFertig = 'atem_fertig';
  static const atemPause = 'atem_pause';
  static const lob1 = 'lob_1';
  static const lob2 = 'lob_2';
  static const lob3 = 'lob_3';
  static const lob4 = 'lob_4';
  static const lob5 = 'lob_5';
  static const lob6 = 'lob_6';
  static const lobOhneHilfe = 'lob_ohne_hilfe';
  static const fehler1 = 'fehler_1';
  static const fehler2 = 'fehler_2';
  static const fehler3 = 'fehler_3';
  static const fehler4 = 'fehler_4';
  static const fehlerWort = 'fehler_wort';
  static const fehlerCode = 'fehler_code';
  static const fehlerNochmal = 'fehler_nochmal';
  static const mgSpieluhrHoer = 'mg_spieluhr_hoer';
  static const mgSpieluhrDu = 'mg_spieluhr_du';
  // ENTFALLEN (UX-Spec 8.9.3, `ende_*`/`elabel_*`): Die guten Enden gibt es
  // nicht mehr. IDs, Texte und Clips bleiben stabil, werden aber nirgends
  // mehr gespielt (test/items_ui_test.dart prüft das).
  static const endeTitel = 'ende_titel';
  static const levelGeschafft = 'level_geschafft';
  static const sterne0 = 'sterne_0';
  static const sterne1 = 'sterne_1';
  static const sterne2 = 'sterne_2';
  static const sterne3 = 'sterne_3';
  static const sterne4 = 'sterne_4';
  static const sterne5 = 'sterne_5';
  static const sterne6 = 'sterne_6';
  static const sterneGefunden1 = 'sterne_gefunden_1';
  static const sterneGefunden2 = 'sterne_gefunden_2';
  static const endeKitzeln = 'ende_kitzeln';
  static const endePartyhut = 'ende_partyhut';
  static const endeBett = 'ende_bett';
  static const endeKakao = 'ende_kakao';
  static const endeSeifenblasen = 'ende_seifenblasen';
  static const endeLuftballon = 'ende_luftballon';
  static const endeKuscheln = 'ende_kuscheln';
  static const endeTanzen = 'ende_tanzen';
  static const endeSchaukel = 'ende_schaukel';
  static const endeWiegenlied = 'ende_wiegenlied';
  static const elabelKitzeln = 'elabel_kitzeln';
  static const elabelPartyhut = 'elabel_partyhut';
  static const elabelBett = 'elabel_bett';
  static const elabelKakao = 'elabel_kakao';
  static const elabelSeifenblasen = 'elabel_seifenblasen';
  static const elabelLuftballon = 'elabel_luftballon';
  static const elabelKuscheln = 'elabel_kuscheln';
  static const elabelTanzen = 'elabel_tanzen';
  static const elabelSchaukel = 'elabel_schaukel';
  static const elabelWiegenlied = 'elabel_wiegenlied';
  static const grummel1a = 'grummel_1a';
  static const grummel1b = 'grummel_1b';
  static const grummel2a = 'grummel_2a';
  static const grummel2b = 'grummel_2b';
  static const grummel3a = 'grummel_3a';
  static const grummel3b = 'grummel_3b';
  static const grummel4a = 'grummel_4a';
  static const grummel4b = 'grummel_4b';
  static const grummel4c = 'grummel_4c';
  static const grummel5a = 'grummel_5a';
  static const grummel5b = 'grummel_5b';
  static const grummel6a = 'grummel_6a';
  static const grummel6b = 'grummel_6b';
  static const grummel7a = 'grummel_7a';
  static const grummel7b = 'grummel_7b';
  static const finale1 = 'finale_1';
  static const finale2 = 'finale_2';
  static const finale3 = 'finale_3';
  static const finale4 = 'finale_4';
  static const finale5 = 'finale_5';
  static const finale6 = 'finale_6';
  static const abspann1 = 'abspann_1';
  static const abspann2a = 'abspann_2a';
  static const abspann2b = 'abspann_2b';
  static const abspann3 = 'abspann_3';
  static const abspann4 = 'abspann_4';
  static const abspann5 = 'abspann_5';
  static const tonTest = 'ton_test';
  static const nameGrummel = 'name_grummel';
  static const namePuschel = 'name_puschel';
  static const nameBrumm = 'name_brumm';
  static const nameWusel = 'name_wusel';
  static const nameDein = 'name_dein';
  static const bsSchnuffi = 'bs_schnuffi';
  static const bsBaeri = 'bs_baeri';
  static const bsRobi = 'bs_robi';
  static const mgSchiebepuzzleS0 = 'mg_schiebepuzzle_s0';
  static const mgSchiebepuzzleS1 = 'mg_schiebepuzzle_s1';
  static const mgSchiebepuzzleS2 = 'mg_schiebepuzzle_s2';
  static const mgSchiebepuzzleKurz = 'mg_schiebepuzzle_kurz';
  static const mgRohreS0 = 'mg_rohre_s0';
  static const mgRohreS1 = 'mg_rohre_s1';
  static const mgRohreS2 = 'mg_rohre_s2';
  static const mgRohreKurz = 'mg_rohre_kurz';
  static const mgWaageS0 = 'mg_waage_s0';
  static const mgWaageS1 = 'mg_waage_s1';
  static const mgWaageS2 = 'mg_waage_s2';
  static const mgWaageKurz = 'mg_waage_kurz';
  static const mgMemoryS0 = 'mg_memory_s0';
  static const mgMemoryS1 = 'mg_memory_s1';
  static const mgMemoryS2 = 'mg_memory_s2';
  static const mgMemoryKurz = 'mg_memory_kurz';
  static const fehlerWaage = 'fehler_waage';
  static const codeAufloesung = 'code_aufloesung';
  static const itemTitel = 'item_titel';
  static const itemKopf = 'item_kopf';
  static const itemGesicht = 'item_gesicht';
  static const itemHals = 'item_hals';
  static const itemKoerper = 'item_koerper';
  static const itemHand = 'item_hand';
  static const itemFuesse = 'item_fuesse';
  static const itemDaneben = 'item_daneben';
  static const itemErsetzt = 'item_ersetzt';
  static const schatzTitel = 'schatz_titel';
  static const schatzLeer = 'schatz_leer';
  static const itemsNeu = 'items_neu';
  static const ilabelKrone = 'ilabel_krone';
  static const ilabelPartyhut = 'ilabel_partyhut';
  static const ilabelKochmuetze = 'ilabel_kochmuetze';
  static const ilabelEimer = 'ilabel_eimer';
  static const ilabelSonnenbrille = 'ilabel_sonnenbrille';
  static const ilabelClownsnase = 'ilabel_clownsnase';
  static const ilabelTaucherbrille = 'ilabel_taucherbrille';
  static const ilabelSchnuller = 'ilabel_schnuller';
  static const ilabelSchal = 'ilabel_schal';
  static const ilabelFliege = 'ilabel_fliege';
  static const ilabelMedaille = 'ilabel_medaille';
  static const ilabelGlocke = 'ilabel_glocke';
  static const ilabelRucksack = 'ilabel_rucksack';
  static const ilabelSchwimmring = 'ilabel_schwimmring';
  static const ilabelFeenfluegel = 'ilabel_feenfluegel';
  static const ilabelSternenpulli = 'ilabel_sternenpulli';
  static const ilabelZauberstab = 'ilabel_zauberstab';
  static const ilabelLuftballon = 'ilabel_luftballon';
  static const ilabelEis = 'ilabel_eis';
  static const ilabelGummiente = 'ilabel_gummiente';
  static const ilabelGummistiefel = 'ilabel_gummistiefel';
  static const ilabelHausschuhe = 'ilabel_hausschuhe';
  static const ilabelFlossen = 'ilabel_flossen';
  static const ilabelRollschuhe = 'ilabel_rollschuhe';
  static const ilabelKuscheltier = 'ilabel_kuscheltier';
  static const ilabelSeifenblasen = 'ilabel_seifenblasen';
  static const ilabelDrachen = 'ilabel_drachen';
  static const ilabelKakaotasse = 'ilabel_kakaotasse';
  static const hilfeZurueck = 'hilfe_zurueck';
  static const levelTorZu = 'level_tor_zu';
  static const levelTorAuf = 'level_tor_auf';
  static const mgSchattenS0 = 'mg_schatten_s0';
  static const mgSchattenS1 = 'mg_schatten_s1';
  static const mgSchattenS2 = 'mg_schatten_s2';
  static const mgSchattenKurz = 'mg_schatten_kurz';
  static const mgSpiegelS0 = 'mg_spiegel_s0';
  static const mgSpiegelS1 = 'mg_spiegel_s1';
  static const mgSpiegelS2 = 'mg_spiegel_s2';
  static const mgSpiegelKurz = 'mg_spiegel_kurz';
  static const mgSternbildS0 = 'mg_sternbild_s0';
  static const mgSternbildS1 = 'mg_sternbild_s1';
  static const mgSternbildS2 = 'mg_sternbild_s2';
  static const mgSternbildKurz = 'mg_sternbild_kurz';
  static const mgWasPasstNichtS0 = 'mg_wasPasstNicht_s0';
  static const mgWasPasstNichtS1 = 'mg_wasPasstNicht_s1';
  static const mgWasPasstNichtS2 = 'mg_wasPasstNicht_s2';
  static const mgWasPasstNichtKurz = 'mg_wasPasstNicht_kurz';
  static const schattenAha = 'schatten_aha';
  static const levelLaterne = 'level_laterne';
  static const levelSchafTor = 'level_schaf_tor';
  static const levelSchafTuer = 'level_schaf_tuer';
  static const levelSchafBett = 'level_schaf_bett';
  static const versteckStart = 'versteck_start';
  static const versteckGefunden = 'versteck_gefunden';
  static const versteckGefundenKurz = 'versteck_gefunden_kurz';
  static const sterne7 = 'sterne_7';
  static const sterne8 = 'sterne_8';
  static const schaefchenBett1 = 'schaefchen_bett_1';
  static const schaefchenBett2 = 'schaefchen_bett_2';
}

/// Anzeigetext je ID (`\n` = Zeilenumbruch), dieselbe Quelle wie der Ton.
const Map<String, String> voiceLineText = {
  'mg_rechnen_s0': 'Zähle die Monde und\ndie Sterne zusammen.\nTippe auf die Zahl!',
  'mg_rechnen_s1': 'Plus zählt zusammen.\nMinus nimmt weg.\nTippe auf die Zahl!',
  'mg_rechnen_s2': 'Rechne die Aufgabe\nim Kopf aus. Tippe\nauf die Zahl!',
  'mg_rechnen_kurz': 'Rechne und tippe\ndie Zahl!',
  'mg_lichterAus_s0': 'Tippe einen Stern\nan: Er und seine\nNachbarn wechseln.\nAlle ins Bett!',
  'mg_lichterAus_s1': 'Tippe einen Stern!\nEr und die Sterne\ndaneben wechseln.\nAlle ins Bett!',
  'mg_lichterAus_s2': 'Ganz viele Sterne!\nDenk nach, bevor\ndu tippst. Bring\nalle ins Bett!',
  'mg_lichterAus_kurz': 'Bring alle Sterne\nins Bett!',
  'mg_wasKommt_s0': 'Schau dir die Reihe\ngut an. Welches\nBild kommt als\nNächstes?',
  'mg_wasKommt_s1': 'Die Reihe hat ein\nMuster. Finde es!\nWelches Bild kommt\nals Nächstes?',
  'mg_wasKommt_s2': 'Knifflig! Finde das\nMuster in der Reihe.\nWas kommt als\nNächstes?',
  'mg_wasKommt_kurz': 'Was kommt als\nNächstes?',
  'mg_spieluhr_s0': 'Hör gut zu. Schau,\nwelche Tasten\nleuchten. Spiel die\nMelodie nach!',
  'mg_spieluhr_s1': 'Die Melodie ist\nlänger. Hör gut zu\nund spiel sie\ndann nach!',
  'mg_spieluhr_s2': 'Noch mehr Töne!\nMerk dir die\nReihenfolge und\nspiel sie nach!',
  'mg_spieluhr_kurz': 'Hör zu und\nspiel nach!',
  'mg_wortraten_s0': 'Das Bild verrät das\nWort. Der erste\nBuchstabe ist da.\nTippe den Rest!',
  'mg_wortraten_s1': 'Das Bild verrät das\nWort. Falscher\nBuchstabe: eine\nKerze geht aus.',
  'mg_wortraten_s2': 'Errate das Wort!\nTippe Buchstaben.\nFalsch: eine Kerze\ngeht aus.',
  'mg_wortraten_kurz': 'Rate das Wort!',
  'mg_codeKnacker_s0': 'Drei Steine sind\nversteckt. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
  'mg_codeKnacker_s1': 'Vier Steine sind\nversteckt. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
  'mg_codeKnacker_s2': 'Knifflig! Mehr\nFarben. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
  'mg_codeKnacker_kurz': 'Knack den Code!',
  'mg_sudoku_s0': 'Jedes Bild darf in\njeder Reihe, Spalte\nund Kasten nur\neinmal sein.',
  'mg_sudoku_s1': 'Fülle die Lücken.\nJedes Bild nur\neinmal pro Reihe,\nSpalte und Kasten.',
  'mg_sudoku_s2': 'Sechs Bilder! Jedes\nnur einmal pro\nReihe, Spalte und\nKasten.',
  'mg_sudoku_kurz': 'Jedes Bild nur\neinmal!',
  'mg_logik_s0': 'Schau die Hinweise:\n= wohnt dort,\n≠ wohnt nicht dort.\nTippe das Haus!',
  'mg_logik_s1': 'Schau die Hinweise:\n= wohnt dort,\n≠ wohnt nicht dort.\nTippe das Haus!',
  'mg_logik_s2': 'Vier Freunde, vier\nHäuser! Schau die\nHinweise: = wohnt\ndort, ≠ nicht dort.',
  'mg_logik_kurz': 'Wer wohnt wo?',
  'profil_titel': 'Wer träumt?\nTippe auf dein Bild.',
  'profil_leer': 'Hallo!\nEin Erwachsener\nrichtet das Spiel\nfür dich ein.',
  'sperre_hinweis': 'Das ist nur für\nErwachsene. Gib das\nGerät deinen Eltern.',
  'profil_hub': 'Schön, dass\ndu da bist!\nWeiter träumen?',
  'profil_hub_fertig': 'Du hast den Traum\ngeschafft! Willst du\nnochmal träumen?',
  'buch_titel': 'Mut-Buch\nHier sammelst du\ndeine Mut-Sterne.',
  'buch_fertig': 'Traumwächter!\nDu hast alle Level\ngeschafft.',
  'pause_titel': 'Pause\nIch warte hier\nauf dich.',
  'uebergabe': 'Hallo! Jetzt bist\ndu dran. Tippe\nauf Los!',
  'setup_figur_titel': 'Wer bist du?\nSuch dir eine Figur\naus und schreib\ndeinen Namen.',
  'setup_figur_fehlt': 'Schreib erst deinen\nNamen.',
  'setup_begleiter_titel': 'Wer kommt mit?\nSuch dir einen\nFreund aus.',
  'setup_begleiter_schnuffi': 'Schnuffi, der Hund.\nEr wedelt gern.',
  'setup_begleiter_baeri': 'Bäri, der Teddy.\nEr kuschelt gern.',
  'setup_begleiter_robi': 'Robi, der Roboter.\nEr blinkt gern.',
  'intro_1a': 'Gute Nacht,\n{K}!',
  'intro_1b': '{B} kuschelt\nsich ganz nah\nan dich.',
  'intro_2': 'Du schläfst ein und\nfällst ganz sanft\nin einen Traum ...',
  'intro_3': 'Da! Aus dem Nebel\nschauen zwei\nKulleraugen.\nWer ist das?',
  'taufe_titel': 'Dein Schlechte-\nTräume-Monsterchen.\nWie heißt es?\nTippe oder wähle.',
  'taufe_fehlt': 'Gib ihm erst einen\nNamen.',
  'taufe_fertig': 'Schöner Name!\nLos geht\'s!',
  'level_start': 'Wisch mit dem\nFinger, dann\ngeht\'s los!',
  'level_nebel': 'Der Nebel kommt!\nLauf weiter!',
  'level_tuer': 'Die Tür ist offen!\nLauf hindurch!',
  'eingeholt_hihi': 'Hihi!',
  'eingeholt': '{N} hat dich\neingeholt und\nkitzelt dich. Morgen\nNacht schaffst du\'s!',
  'hilfe_knopf': 'Erst atmen,\ndann hilft dir\ndein Freund.',
  'hilfe_keine': 'Keine Hilfe mehr.\nAber du schaffst\ndas!',
  'atem_anleitung': 'Drück und halte\nfest. Atme tief ein.',
  'atem_puste': 'Puste den Nebel weg!',
  'atem_zu_kurz': 'Etwas länger\neinatmen!',
  'atem_nochmal': 'Noch einmal: drück\nund halte fest.',
  'atem_fertig': 'Super gemacht!\nDein Freund hilft\ndir jetzt.',
  'atem_pause': 'Wir atmen kurz\nzusammen. Der Nebel\nwartet.',
  'lob_1': 'Super gemacht!',
  'lob_2': 'Toll! Das hast du\ngeschafft!',
  'lob_3': 'Genau richtig!',
  'lob_4': 'Klasse, du bist\nschlau!',
  'lob_5': 'Wunderbar!',
  'lob_6': 'Mutig und clever!',
  'lob_ohne_hilfe': 'Ganz ohne Hilfe!\nEin Extra-Stern\nfür dich!',
  'fehler_1': 'Fast! Probier es\nnochmal.',
  'fehler_2': 'Hoppla! Schau noch\neinmal genau.',
  'fehler_3': 'Nicht schlimm.\nVersuch es nochmal.',
  'fehler_4': 'Das schaffst du!',
  'fehler_wort': 'Neues Wort!\nVersuch es nochmal.',
  'fehler_code': 'Neuer Code!\nVersuch es nochmal.',
  'fehler_nochmal': 'Noch mal!\nDu schaffst das.',
  'mg_spieluhr_hoer': 'Hör gut zu ...',
  'mg_spieluhr_du': 'Jetzt du!',
  'ende_titel': '{N} ist ganz\nklein. Was machst\ndu mit ihm?',
  'level_geschafft': 'Guten Morgen!\nDu hast es\ngeschafft!',
  'sterne_0': 'Die hattest du\nschon. Weiter so!',
  'sterne_1': 'Du bekommst einen\nMut-Stern!',
  'sterne_2': 'Du bekommst zwei\nMut-Sterne!',
  'sterne_3': 'Du bekommst drei\nMut-Sterne!',
  'sterne_4': 'Du bekommst vier\nMut-Sterne!',
  'sterne_5': 'Du bekommst fünf\nMut-Sterne!',
  'sterne_6': 'Du bekommst sechs\nMut-Sterne!',
  'sterne_gefunden_1': 'Einen davon hast\ndu unterwegs\ngefunden!',
  'sterne_gefunden_2': 'Zwei davon hast du\nunterwegs gefunden!',
  'ende_kitzeln': 'Du kitzelst ihn am\nBauch. Er kichert\nund kugelt sich\nvor Lachen.',
  'ende_partyhut': 'Du setzt ihm einen\nPartyhut auf. Er\ndreht sich im Kreis\nund strahlt.',
  'ende_bett': 'Du deckst ihn warm\nzu. Er gähnt,\nkuschelt sich ein\nund schläft.',
  'ende_kakao': 'Ihr trinkt warmen\nKakao zusammen. Er\nbekommt einen\nSchaum-Bart.',
  'ende_seifenblasen': 'Du pustest\nSeifenblasen. Er\nhüpft ihnen nach\nund kichert.',
  'ende_luftballon': 'Du gibst ihm einen\nLuftballon. Er\nschwebt ein Stück\nund winkt dir zu.',
  'ende_kuscheln': 'Du und dein Freund\nnehmt ihn in den\nArm. Es wird ganz\nwarm und weich.',
  'ende_tanzen': 'Die Spieluhr spielt.\nIhr tanzt zu dritt\nim Kreis. Er wippt\nim Takt mit.',
  'ende_schaukel': 'Du setzt ihn auf\neine Schaukel aus\nWolken. Hoch und\nrunter, er jauchzt.',
  'ende_wiegenlied': 'Du singst ihm ein\nWiegenlied vor. Er\nsummt leise mit\nund wird müde.',
  'elabel_kitzeln': 'Kitzeln',
  'elabel_partyhut': 'Partyhut',
  'elabel_bett': 'Ins Bett',
  'elabel_kakao': 'Kakao',
  'elabel_seifenblasen': 'Seifenblasen',
  'elabel_luftballon': 'Luftballon',
  'elabel_kuscheln': 'Kuscheln',
  'elabel_tanzen': 'Tanzen',
  'elabel_schaukel': 'Wolkenschaukel',
  'elabel_wiegenlied': 'Wiegenlied',
  'grummel_1a': 'Schau mal! Sein\nSchmollmund wird\nganz weich.',
  'grummel_1b': 'Er lächelt dich\nganz lieb an.',
  'grummel_2a': 'Er hat eine\nSchleife am Ohr!',
  'grummel_2b': 'Sie steht ihm\nrichtig gut.',
  'grummel_3a': 'Er hebt sein\nÄrmchen ...',
  'grummel_3b': 'Er winkt dir zu.\nHallo!',
  'grummel_4a': 'Oh! Er zittert.\nEr hat Angst vor\nder Dunkelheit.',
  'grummel_4b': 'Darum macht er\nden Nebel. Leuchte\nihm mit deiner\nLampe.',
  'grummel_4c': 'Jetzt zittert er\nnicht mehr. Seine\nAugen sind weich.',
  'grummel_5a': 'Er geht zu\ndeinem Freund.',
  'grummel_5b': 'Er nimmt ihn\nan die Hand.',
  'grummel_6a': 'Er hat eine\nZipfelmütze\ngefunden!',
  'grummel_6b': 'Jetzt ist ihm\nschön warm.',
  'grummel_7a': 'Rund um ihn\nglitzert es!',
  'grummel_7b': 'Sein Nebel wird\nzu Sternenstaub.',
  'finale_1': 'Der Nebel ist weg.\nAber es ist so\ndunkel. Er zittert.',
  'finale_2': 'Du hast etwas\nfür ihn: ein\nNachtlicht!',
  'finale_3': 'Schenk es ihm!\nTippe auf das\nNachtlicht.',
  'finale_4': 'Er macht es an.\nEs ist warm und\nhell. Er wächst!',
  'finale_5': 'Er ist jetzt ein\nTraumwächter! Er\nscheucht schlechte\nTräume fort.',
  'finale_6': 'Danke, Traumwächter!\nPass gut auf alle\nTräume auf.',
  'abspann_1': 'Guten Morgen!\nDu bist aufgewacht.',
  'abspann_2a': 'Du warst auf der\nWolkenwiese und im\nSpielzimmer.',
  'abspann_2b': 'Du warst unter\nWasser und im\nSüßigkeitenwald.',
  'abspann_3': 'Aus dem Monsterchen\nwurde ein Freund.\nDas hast du mit\nMut geschafft.',
  'abspann_4': 'Heute Nacht passt\ner auf dich auf.\nGute Nacht und\nschlaf schön!',
  'abspann_5': 'Ende\nDanke fürs Träumen!',
  'ton_test': 'So klingt die Sprache.',
  'name_grummel': 'Grummel',
  'name_puschel': 'Puschel',
  'name_brumm': 'Brumm',
  'name_wusel': 'Wusel',
  'name_dein': 'Dein Monsterchen',
  'bs_schnuffi': 'Schnuffi',
  'bs_baeri': 'Bäri',
  'bs_robi': 'Robi',
  'mg_schiebepuzzle_s0': 'Schiebe die Teile.\nMach das Bild\nwieder ganz!\nTippe ein Teil an.',
  'mg_schiebepuzzle_s1': 'Schiebe die Teile\nin die Lücke, bis\ndas Bild wieder\nganz ist.',
  'mg_schiebepuzzle_s2': 'Knifflig! Denk ein\npaar Züge voraus\nund leg das Bild\nwieder ganz.',
  'mg_schiebepuzzle_kurz': 'Leg das Bild\nwieder ganz!',
  'mg_rohre_s0': 'Dreh die Rohre mit\nTippen. Der Strom\nsoll vom Mond ins\nGlas fließen.',
  'mg_rohre_s1': 'Tippe ein Rohr: es\ndreht sich. Verbinde\nMond und Glas. Nicht\nalle Rohre helfen.',
  'mg_rohre_s2': 'Viele Rohre! Finde\nden Weg vom Mond\nins Glas. Manche\nRohre sind Umwege.',
  'mg_rohre_kurz': 'Verbinde Mond\nund Glas!',
  'mg_waage_s0': 'Die Waage hängt\nschief. Zähle die\nPunkte: Welches\nGewicht fehlt?',
  'mg_waage_s1': 'Rechne aus: Welches\nGewicht fehlt, damit\ndie Waage gerade\nhängt?',
  'mg_waage_s2': 'Beide Seiten müssen\ngleich viel wiegen.\nRechne und tippe das\nfehlende Gewicht!',
  'mg_waage_kurz': 'Welches Gewicht\nfehlt?',
  'mg_memory_s0': 'Dreh zwei Karten um.\nGleiche Bilder\nsind ein Paar.\nFinde alle!',
  'mg_memory_s1': 'Merk dir, wo die\nBilder liegen. Finde\nalle Paare, ehe die\nZeit um ist.',
  'mg_memory_s2': 'Viele Karten und\nähnliche Bilder.\nSchau genau hin und\nfinde alle Paare!',
  'mg_memory_kurz': 'Finde alle Paare!',
  'fehler_waage': 'Die Waage kippt!\nProbier ein anderes\nGewicht.',
  'code_aufloesung': 'Fast geschafft!\nAuf zum neuen Code!',
  'item_titel': '{N} ist ganz\nklein. Such ihm ein\nGeschenk aus!',
  'item_kopf': 'Er setzt es sich\nauf den Kopf.\nWie lustig!',
  'item_gesicht': 'Er trägt es im\nGesicht. Wie\nlustig!',
  'item_hals': 'Er legt es um\nden Hals. Wie\nschick!',
  'item_koerper': 'Er zieht es an.\nWie gut es\nihm steht!',
  'item_hand': 'Er hält es\nfest in der Hand.\nWie schön!',
  'item_fuesse': 'Er schlüpft hinein.\nJetzt kann er\nloslaufen!',
  'item_daneben': 'Das darf mit ihm\nkommen. Er freut\nsich riesig!',
  'item_ersetzt': 'Das andere Teil\nliegt jetzt im\nSchatzkästchen.',
  'schatz_titel': 'Hier sind seine\nSachen. Tippe, was\ner anziehen soll.',
  'schatz_leer': 'Noch ist es leer.\nNach jedem Level\ngibt es ein\nGeschenk.',
  'items_neu': 'Grummel hat\nGeschenke\nbekommen!',
  'ilabel_krone': 'Krone',
  'ilabel_partyhut': 'Partyhut',
  'ilabel_kochmuetze': 'Kochmütze',
  'ilabel_eimer': 'Eimer',
  'ilabel_sonnenbrille': 'Sonnenbrille',
  'ilabel_clownsnase': 'Clownsnase',
  'ilabel_taucherbrille': 'Taucherbrille',
  'ilabel_schnuller': 'Schnuller',
  'ilabel_schal': 'Schal',
  'ilabel_fliege': 'Fliege',
  'ilabel_medaille': 'Medaille',
  'ilabel_glocke': 'Glöckchen',
  'ilabel_rucksack': 'Rucksack',
  'ilabel_schwimmring': 'Schwimmring',
  'ilabel_feenfluegel': 'Feenflügel',
  'ilabel_sternenpulli': 'Sternenpulli',
  'ilabel_zauberstab': 'Zauberstab',
  'ilabel_luftballon': 'Luftballon',
  'ilabel_eis': 'Eis',
  'ilabel_gummiente': 'Gummiente',
  'ilabel_gummistiefel': 'Gummistiefel',
  'ilabel_hausschuhe': 'Hausschuhe',
  'ilabel_flossen': 'Flossen',
  'ilabel_rollschuhe': 'Rollschuhe',
  'ilabel_kuscheltier': 'Kuscheltier',
  'ilabel_seifenblasen': 'Seifenblasen',
  'ilabel_drachen': 'Drachen',
  'ilabel_kakaotasse': 'Kakaotasse',
  'hilfe_zurueck': 'Du hast eine\nHilfe zurück!',
  'level_tor_zu': 'Das Tor ist noch zu.\nDer Kristall öffnet\nes. Such ihn!',
  'level_tor_auf': 'Das Tor ist offen!\nLauf nach oben!',
  'mg_schatten_s0': 'Wer macht den\nSchatten? Tippe\nauf das Bild!',
  'mg_schatten_s1': 'Ein Schatten an der\nWand! Wer macht\nihn? Tippe das\nBild an.',
  'mg_schatten_s2': 'Der Schatten kann\ngedreht sein, oder\nzwei Dinge machen\nihn. Schau genau!',
  'mg_schatten_kurz': 'Wer macht den\nSchatten?',
  'mg_spiegel_s0': 'Der Teich spiegelt\ndas Bild. Tippe die\nFelder im Wasser!',
  'mg_spiegel_s1': 'Oben ist das Bild,\nunten der Teich.\nMach das Spiegel-\nbild im Wasser!',
  'mg_spiegel_s2': 'Spiegle das Bild!\nNoch mal tippen:\nAus dem Stern wird\nein Mond.',
  'mg_spiegel_kurz': 'Spiegle das Bild\nim Teich!',
  'mg_sternbild_s0': 'Tippe die Sterne:\nerst einen Punkt,\ndann zwei, dann\ndrei …',
  'mg_sternbild_s1': 'Tippe die Sterne\nvon 1 an der Reihe\nnach. Dann siehst\ndu ein Bild!',
  'mg_sternbild_s2': 'Welche Zahl kommt\nals Nächstes? Mal\nin Zweier-Schritten,\nmal rückwärts!',
  'mg_sternbild_kurz': 'Verbinde die\nSterne!',
  'mg_wasPasstNicht_s0': 'Ein Bild passt\nnicht dazu. Tippe\nes an!',
  'mg_wasPasstNicht_s1': 'Schau genau: Ein\nBild ist anders.\nTippe es an!',
  'mg_wasPasstNicht_s2': 'Eins ist anders:\nArt, Richtung, Zahl\noder Größe. Welches\npasst nicht?',
  'mg_wasPasstNicht_kurz': 'Was passt nicht?',
  'schatten_aha': 'Siehst du? Es war\nnur ein Schatten!',
  'level_laterne': 'Die Laterne brennt!\nHier bleibt der\nNebel kurz stehen.',
  'level_schaf_tor': 'Ein Schäfchen!\nEs läuft dir nach.\nNimm es mit durchs\nTor!',
  'level_schaf_tuer': 'Ein Schäfchen!\nEs läuft dir nach.\nNimm es mit durch\ndie Tür!',
  'level_schaf_bett': 'Schlaf gut,\nSchäfchen! Das gibt\nLicht gegen den\nNebel.',
  'versteck_start': '{N} spielt\nVerstecken!',
  'versteck_gefunden': 'Gefunden!\nEr kichert und wird\nein Stück kleiner.',
  'versteck_gefunden_kurz': 'Gefunden!',
  'sterne_7': 'Du bekommst sieben\nMut-Sterne!',
  'sterne_8': 'Du bekommst acht\nMut-Sterne!',
  'schaefchen_bett_1': 'Ein Schäfchen\nschläft jetzt\nim Bett!',
  'schaefchen_bett_2': 'Zwei Schäfchen\nschlafen jetzt\nim Bett!',
};

/// IDs, die die Audiodatei einer anderen ID mitnutzen.
const Map<String, String> voiceFileAlias = {
  'mg_logik_s1': 'mg_logik_s0',
};
