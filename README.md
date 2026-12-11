# Performance

Performance est une application de bureau native Windows 10/11, réécrite en **C# / .NET 8 / WPF**. Le projet ne dépend plus de Flutter ni de Dart.

## Développement

Prérequis : Windows 10/11 et le SDK .NET 8.

```powershell
dotnet restore src/Performance/Performance.csproj
dotnet run --project src/Performance/Performance.csproj
```

## Compilation

```powershell
dotnet publish src/Performance/Performance.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o build/publish
```

## GitHub Actions et Releases

Chaque push sur `main` lance une compilation Windows sur GitHub Actions. Le workflow :
- compile et publie l'application WPF en autonome (runtime win-x64) ;
- crée `Performance-Setup.exe` avec Inno Setup ;
- crée `Performance-Portable.zip` ;
- publie les deux fichiers dans une nouvelle GitHub Release.

Aucun secret de signature de code n'est nécessaire. Les fichiers publiés ne sont pas signés numériquement.

## Fonctionnalités de cette première base C#

- Tableau de bord sombre.
- Mesure CPU via les compteurs système Windows.
- Utilisation de la mémoire RAM et du disque C:.
- Liste des processus, PID, CPU et mémoire.
- Recherche de processus et fermeture avec confirmation.
- Mesures réalisées localement sur le PC.

## Feuille de route

1. Gestionnaire de processus avancé.
2. Centre d'optimisation.
3. Surveillance du matériel.
4. Mode jeu.
5. Historique et statistiques.
6. Personnalisation de l'interface.

Les actions sensibles restent explicites et demandent confirmation.
