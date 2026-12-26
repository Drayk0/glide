<img src="docs/icon.png" width="96" alt="">

# Glide

Le défilement fluide pour toutes les souris à molette sur macOS. Chaque cran devient un petit mouvement continu au lieu d'un saut. Le trackpad et la Magic Mouse ne changent pas.

Sans compte, sans suivi. La seule requête réseau de Glide est une vérification quotidienne de nouvelle version sur GitHub, que tu peux couper dans les Réglages.

[**Télécharger pour Mac**](https://github.com/Drayk0/glide/releases/latest/download/Glide.dmg) · [English](README.md)

![Les réglages de défilement de Glide : distance, durée, courbe, accélération et zone d'essai](docs/screenshot.fr.png)

## Installer

macOS 14 ou plus récent, Apple Silicon ou Intel.

1. [Télécharge Glide.dmg](https://github.com/Drayk0/glide/releases/latest/download/Glide.dmg), ouvre-le et glisse **Glide** sur le dossier Applications.
2. Ouvre-le. macOS le bloque la première fois, car l'appli n'est pas notariée par Apple. Clique sur **Terminé**.
3. Va dans **Réglages Système › Confidentialité et sécurité**, descends et clique sur **Ouvrir quand même**.

Ou fais tout avec une seule commande dans le Terminal, sans cet avertissement :

```sh
curl -fsSL https://raw.githubusercontent.com/Drayk0/glide/main/install.sh | bash
```

Autorise ensuite Glide dans **Réglages Système › Confidentialité et sécurité › Accessibilité**. Il en a besoin pour changer l'effet de la molette. Si tu avais la version 1.0, retire Glide de cette liste puis ajoute-le de nouveau, une seule fois. Les mises à jour suivantes gardent l'autorisation.

Glide s'ajoute à l'ouverture de session au premier lancement. Ça se coupe dans ses réglages.

## Ce que ça fait

- Cinq courbes, avec distance, durée et accélération au choix, et une zone pour les essayer
- Des règles par appli : désactivé, réglages généraux, ou réglages à part
- Se coupe tout seul dans les jeux
- **⌃⌥S** active ou coupe Glide de partout (se change)
- ⇧ + molette défile sur le côté ; le zoom avec ⌘, ⌥ ou ⌃ + molette ne change pas
- Peut inverser la molette sans toucher au trackpad
- En français et en anglais, selon la langue du Mac

Glide est dans la barre des menus, sous l'icône de souris. Si tu ne la vois pas, ta barre des menus est peut-être pleine.

Avec une molette haute résolution, chaque petit pas compte comme un cran : baisse la distance si ça défile trop vite.

## Mises à jour

Une fois par jour, Glide demande à GitHub s'il y a une nouvelle version. Tu choisis la suite dans les **Réglages** :

- **Me prévenir** (par défaut) : une notification qui ouvre la page de la version. Rien ne s'installe sans toi.
- **Automatiques** : la mise à jour s'installe quand la fenêtre de réglages est fermée. Tes réglages sont gardés.
- **Ne pas vérifier** : Glide n'utilise jamais le réseau.

Une mise à jour ne s'installe que si elle porte la signature du développeur.

## Le compiler soi-même

Demande macOS 14 et Xcode 15.3 ou plus récent (ou ses outils en ligne de commande, Swift 5.10).

```sh
./build.sh            # crée build/Glide.app
./build.sh --install  # le copie dans /Applications et le lance
./build.sh --release  # appli universelle, dans build/Glide.dmg et build/Glide.zip
```

L'appli est signée avec ton certificat Apple Development si tu en as un, sinon ad hoc. Avec une signature ad hoc, macOS voit chaque compilation comme une nouvelle appli : retire Glide de la liste Accessibilité puis ajoute-le de nouveau.

Auto-test : `swift build && .build/debug/Glide --selftest`

## Désinstaller

Dans les **Réglages**, clique sur **Désinstaller Glide…** Il retire l'appli, ses réglages, son ouverture au démarrage et son accès Accessibilité.

## Licence

[MIT](LICENSE) © 2026 Drayk0
