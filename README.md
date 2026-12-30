<p align="center"><img src="docs/icone.png" width="128" alt=""></p>
<h1 align="center">MyNotch</h1>
<p align="center">Musique, calendrier, météo et minuteur, dans l’encoche de ton Mac.<br>Gratuite et libre. macOS 14 ou plus récent.</p>

<p align="center"><a href="https://github.com/aloisbalaguer-spec/MyNotch/releases/latest/download/MyNotch.dmg"><b>Télécharger pour Mac</b></a> · <a href="https://aloisbalaguer-spec.github.io/MyNotch/">Guide d’installation</a></p>

*A tabbed, customizable notch for macOS. The app is available in English and French.*

## Installer

1. Ouvre le fichier téléchargé, puis fais glisser MyNotch dans **Applications**.
2. Ouvre MyNotch. macOS la bloque, c’est normal : clique sur **Terminé**.
3. Dans **Réglages Système**, **Confidentialité et sécurité**, tout en bas, clique sur **Ouvrir quand même**.
4. Clique sur **Ouvrir**, puis confirme avec Touch ID ou ton mot de passe.

macOS affiche cet avertissement parce que MyNotch est un projet personnel, qu’Apple n’a pas vérifié.

## Ce qu’elle fait

- **Musique** : morceau en cours, commandes, favoris.
- **Calendrier et rappels** : ta journée d’un coup d’œil.
- **Temps** : minuteur, chronomètre et Pomodoro.
- **Météo**, **appareils Bluetooth** et **étagère** pour poser des fichiers.
- **Notes**, **presse-papiers** (désactivé au départ) et **état du Mac**.
- **Zones de fenêtres** : amène une fenêtre vers l’encoche, choisis parmi 12 dispositions, elle se range. macOS demande l’autorisation Accessibilité.
- **Profil selon l’heure** : l’encoche change toute seule aux heures choisies.
- **Personnalisation** : couleurs, taille, contenu de chaque onglet, profils liés aux modes de concentration.

## Mises à jour

Elles se téléchargent seules et s’installent quand tu quittes MyNotch.

## Tes données

Elles restent sur ton Mac. Trois services en ligne sont utilisés :

- **Open-Meteo**, pour la météo : le nom de la ville cherchée ou ta position, arrondie à 1 km.
- **LRCLIB**, pour les paroles : le titre et l’artiste du morceau. Les paroles se coupent dans les réglages.
- **GitHub**, pour chercher les mises à jour.

## Compiler

Ouvre `boringNotch.xcodeproj` dans Xcode, puis lance le schéma `boringNotch`. Le dossier `publication/` contient les scripts qui fabriquent le `.dmg`.

## Origine et licence

MyNotch est une version modifiée de [Boring Notch](https://github.com/TheBoredTeam/boring.notch), créé par TheBoredTeam et ses contributeurs. Les modifications datent de décembre 2026 : encoche à onglets, réglages, profils, minuteur, météo, Bluetooth, notes, presse-papiers, état du Mac, zones de fenêtres et première ouverture. Ce projet n’est pas affilié à l’équipe d’origine.

Le code est distribué sous licence [GPL-3.0](LICENSE), comme l’original. Les bibliothèques utilisées et leurs licences sont dans [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES). Données météo : [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0).
