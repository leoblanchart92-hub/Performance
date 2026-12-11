# Performance

Application desktop Windows construite avec Flutter et Dart : monitoring local, outils d'optimisation explicites et mises a jour depuis les GitHub Releases.

## Developpement
1. Installer Flutter stable et activer le support desktop Windows.
2. Executer flutter pub get.
3. Lancer avec flutter run -d windows.

## Compilation automatisee
Le workflow .github/workflows/release.yml compile sur un runner Windows GitHub Actions.
- Un push de tag v* declenche l'analyse Dart, les tests, la compilation Flutter Windows et la creation de l'installateur Inno Setup.
- L'installateur Performance-Setup.exe est publie dans une GitHub Release.
- workflow_dispatch lance une compilation manuelle et fournit un artefact dans Actions.

Pour publier une version, mettre a jour la version dans pubspec.yaml, pousser les commits, puis pousser un tag correspondant, par exemple v0.1.1.

## Mises a jour
L'application interroge la derniere GitHub Release, compare le tag a la version installee, puis propose de telecharger et lancer l'installateur. L'installation est explicite et demande confirmation. La release doit contenir l'asset Performance-Setup.exe.

## Fonctionnalites
- Interface gaming sombre Flutter.
- CPU, RAM et espace disque via les interfaces Windows CIM/PowerShell.
- Identification du GPU (nom du materiel ; charge GPU et temperatures non encore exposees de facon generique).
- Processus Windows, liste et fermeture avec confirmation.
- Outils Windows : applications au demarrage, nettoyage du dossier temporaire utilisateur avec confirmation, profil Hautes performances.
- Verification et installation guidee des mises a jour GitHub.

## Securite et limites
- Cible Windows 10/11 64 bits.
- Les mesures sont lues localement ; aucune telemetrie n'est envoyee.
- Certaines mesures (temperature, charge GPU, capteurs) dependent du materiel et des pilotes.
- Les actions systeme ne sont pas lancees sans action explicite de l'utilisateur.
