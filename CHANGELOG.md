# Changelog

## À venir

- **Robustesse `SimpleUpdater`, version CLI & `Preferences` (Passe 4)** :
  - Déport de la vérification SHA-256, de l’extraction `ditto` et du contrôle `codesign` hors `@MainActor` (`Task.detached`) et drainage concurrent stdout/stderr avant `waitUntilExit()` dans `SimpleUpdater` (zéro blocage UI et zéro deadlock > 64 Ko).
  - Remplacement du repli `"dev"` par `"0.11.1"` dans `AppVersion.short` (`SimpleText --version` affiche `SimpleText 0.11.1` hors bundle), suppression des casts forcés `as! T` dans `Preferences`, nettoyage incrémental `lproj` dans `Scripts/bundle.sh`, et ajout de `Esc` (`.cancelAction`) / `.accessibilityLabel` / `.monospacedDigit()` dans `UpdateView`.
- **Fiabilité Markdown, encodages & TextKit 2 (Passe 3)** :
  - Conservation complète de l’état multi-lignes des lexers embarqués dans les blocs de code Markdown (chaînes multi-lignes Swift/Python, commentaires imbriqués) via un champ `LexState.fence` dédié, et respect strict de CommonMark 4.5 pour la fermeture des clôtures (` ``` ` avec texte suiveur ne ferme plus prématurément le bloc).
  - Prise en charge des parenthèses équilibrées dans les URL de liens Markdown (`[Swift](https://…/Swift_(programming_language))`) et mise en forme des spans de code occupant toute une ligne (`` `code` ``).
  - Écriture automatique du BOM lors du passage explicite en UTF-16 LE/BE (`TextDocument.setEncoding`), garantissant qu’un fichier UTF-16 enregistré par SimpleText se rouvre toujours comme texte et non comme binaire.
  - Surlignage incrémental optimisé : découpage par tranches de 65 536 unités sur les collages massifs, court-circuit RTF, bornage de `GenericLexer`, filtrage des notifications `UserDefaults` redondantes lors du redimensionnement et synchronisation en direct de la gouttière (`frameDidChangeNotification`).
- **Ergonomie & accessibilité (Passe 3)** :
  - `Aller à la ligne` (`⌘L`) accepte désormais la syntaxe `ligne:colonne` (ex. `42:10`) avec tolérance aux espaces.
  - Chiffres tabulaires (`.monospacedDigit()`) sur tous les compteurs de la barre d’état, libellés d’accessibilité (`.accessibilityLabel`) sur la barre d’état et *À propos*, et date de build propre hors bundle.

- **Corrections fichiers, Markdown & captures** :
  - Prise en charge complète des fichiers UTF-16 (LE et BE avec BOM) dans `TextFile.isBinary` : un fichier enregistré en UTF-16 depuis SimpleText se rouvre désormais sans être refusé comme binaire.
  - Respect de la règle CommonMark pour les tirets bas intralexicaux en Markdown (`foo_bar_baz` n'est plus mis en italique ni masqué en mode balises cachées).
  - Réinitialisation de `isRichText` à `false` lors de la relecture d'un contenu texte brut dans un document précédemment enrichi.
  - Correction du rendu `--snapshot` en mode sans écran (détection d'image noire `CGWindowListCreateImage` avec repli automatique `cacheDisplay` + rendu direct des fragments TextKit 2 via `NSTextLayoutFragment.draw(at:in:)`).
- **Durcissement & mise en page compacte (Passe 2)** :
  - Normalisation systématique en mémoire (`LineEnding.normalize`) pour les fichiers mixtes à majorité LF contenant quelques `CRLF`/`CR` isolés (garantit l'invariant LF interne sans `\r` résiduel).
  - Mise à jour atomique dans `SimpleUpdater` (`$STAGED` + `$BACKUP` avec restauration automatique en cas d'échec, via variables d'environnement sans interpolation shell) et comparaison SemVer 2.0 avec pré-versions (`1.0.0 > 1.0.0-beta.1`, `beta.2 > beta.1`).
  - Garde `.lineLimit(1)` / `.fixedSize` sur la barre d'état et vérification visuelle en fenêtre compacte `900×600` (`--view compact`).
- **Conformité famille Simple & CLI** :
  - Ajout des drapeaux CLI `--version` / `-v`, `--help` / `-h`, `--self-test` et `--view about|shortcuts|settings|help`.
  - Fenêtre *À propos* harmonisée (largeur 650, section *Points forts*, lien cliquable `cie Adrien M (adrien-m.net)`, mention GPL v3+ et zéro télémétrie, badge `↑ MAJ` ambre, date de build).
  - Barre d'état alignée (`? aide`, `⌘/ raccourcis`, version, puis `↑ MAJ vX` en ambre), Réglages réordonnés (Langue → Mises à jour → Éditeur → Note de confidentialité), palette `Theme.swift` complétée (`laneSelected`, `header`), lien `adrien-m.net/software` dans le `README.md`.

## 0.11.0 — 2026-10-23

- Présentation › Masquer les balises Markdown (`⌥⌘M`, aussi dans les réglages) : `#`, `**`, `*`, `~~`, `` ` ``, `[ ]`, `(url)` et `>` disparaissent de toutes les lignes sauf celle du curseur, où ils reviennent estompés pour éditer. Le fichier ne change pas.
- Un réglage booléen peut se passer en argument (`-hideMarkdownMarkup 1`), utile avec `--snapshot`.
- Texte enrichi : les fichiers RTF s'ouvrent avec leurs polices et couleurs, s'éditent (menu Format : gras `⌘B`, italique `⌘I`, souligné `⌘U`, alignement, polices `⌘T`, couleurs `⇧⌘C`) et s'enregistrent en RTF. Le noir s'affiche dans la couleur du thème et reste noir dans le fichier. Format › Convertir en texte enrichi ou brut, dans une copie pour un fichier déjà enregistré. RTFD (avec images) non pris en charge.

## 0.10.0 — 2026-10-23

- Markdown mis en forme pendant l'édition : titres plus grands, gras, italique, barré (`~~…~~`), liens soulignés, code en ligne sur une tuile, marqueurs estompés. Le balisage reste visible.
- Fichier › Ouvrir l'élément récent et Présentation › Activer le mode plein écran n'apparaissent plus en double : ce sont les éléments d'AppKit qui servent.
- `SIMPLETEXT_SNAPSHOT_MENU=<menu>` liste un menu en mode `--snapshot`.

## 0.9.0 — 2026-10-23

Première version de SimpleText, native (Swift, AppKit, TextKit 2), sans aucune dépendance.

- Documents AppKit : onglets, Ouvrir récent, Dupliquer, Renommer, Déplacer, versions, restauration au lancement.
- Tout fichier texte s'ouvre, quelle que soit son extension ; les binaires sont refusés. Encodage et fins de ligne détectés et conservés, indentation lue dans le fichier.
- Panneau d'ouverture avec case « Afficher les fichiers masqués ».
- Éditeur de code : numéros de ligne, ligne courante, indentation automatique, lignes dupliquées, supprimées ou déplacées, commentaires en une touche, recherche et remplacement, aller à la ligne.
- Palette sombre de la famille Simple ; barre d'état ; À propos, réglages, raccourcis (⌘/), aide (⌘?).
- Coloration incrémentale par tranches, 1 Mo de Swift en 226 ms ; au-delà de 4 Mo le texte reste brut.
- Application universelle de 3,0 Mo, signée ; `--snapshot` pour vérifier sans écran.
