# Performance

Application desktop Windows construite avec Flutter et Dart : monitoring local, outils d'optimisation explicites et mises a jour depuis les GitHub Releases.

## Developpement
1. Installer Flutter stable et activer le support desktop Windows.
2. Executer flutter pub get.
3. Lancer avec flutter run -d windows.

## Compilation automatisee
Le workflow .github/workflows/release.yml compile sur un runner Windows GitHub Actions a chaque push sur main.
- Analyse Dart, tests et compilation Flutter Windows.
- Creation de Performance-Setup.exe (installateur Inno Setup).
- Creation de Performance-Portable.zip (application autonome, sans installation).
- Les deux fichiers sont publies dans une nouvelle GitHub Release sur main.
- workflow_dispatch lance aussi une compilation manuelle ; les fichiers sont disponibles dans les artefacts Actions.

## Mises a jour
L'application interroge la derniere GitHub Release et compare les versions. Une installation Setup telecharge Performance-Setup.exe ; une version portable telecharge Performance-Portable.zip, ferme l'application, remplace ses fichiers puis la relance. La mise a jour demande confirmation.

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
