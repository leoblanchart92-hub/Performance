# Performance — PC Monitor & Optimizer

Application desktop Windows 10/11 de surveillance et d'optimisation, avec une interface gaming sombre.

## Fonctionnalites de la premiere version
- Tableau de bord en temps reel : CPU, RAM, disque systeme et debit reseau.
- Graphiques d'historique CPU/RAM/disque/reseau.
- Liste des processus avec recherche, consommation CPU/memoire et fermeture apres confirmation.
- Outils de maintenance : nettoyage du dossier temporaire utilisateur avec confirmation, ouverture du nettoyage Windows et des parametres des applications au demarrage.
- Activation a la demande du profil Windows Hautes performances.
- GPU NVIDIA via `nvidia-smi`, si le pilote le fournit ; les autres GPU sont signales comme non disponibles plutot que de montrer une fausse valeur.

## Installation
1. Installer Python 3.10+ et cocher « Add Python to PATH ».
2. Double-cliquer sur `run.bat`. Le script cree un environnement virtuel et installe les dependances.
3. Ou installer manuellement : `python -m pip install -r requirements.txt`, puis `python main.py`.

## Creer l'executable Windows
Double-cliquer sur `build.bat`. PyInstaller genere le dossier `dist/Performance/` avec `Performance.exe`.

## Securite et limites
- Aucune optimisation n'est appliquee automatiquement : chaque action systeme est declenchee par l'utilisateur.
- Le nettoyage ne vise que le dossier temporaire du compte courant ; les fichiers verrouilles ou inaccessibles sont ignores.
- La fermeture d'un processus demande une confirmation et peut faire perdre des donnees non enregistrees.
- Les donnees GPU et temperatures dependent du materiel et des pilotes. L'absence de donnees est indiquee explicitement.
- Le profil Hautes performances peut augmenter consommation et temperature ; il est optionnel et reversible dans les parametres Windows.
