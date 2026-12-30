# Setup complet de l'application Police Concours BF.
# A lancer depuis le dossier du projet :  .\setup.ps1
Write-Host "== 1/4 Generation des plateformes natives (android/ios) ==" -ForegroundColor Cyan
flutter create --project-name police_concours_bf .

Write-Host "== 2/4 Dependances ==" -ForegroundColor Cyan
flutter pub get

Write-Host "== 3/4 Icone de l'application ==" -ForegroundColor Cyan
dart run flutter_launcher_icons

Write-Host "== 4/4 Ecran de chargement (splash) ==" -ForegroundColor Cyan
dart run flutter_native_splash:create

Write-Host ""
Write-Host "Setup termine. Le logo et le splash sont appliques." -ForegroundColor Green
Write-Host "Branche ton telephone puis lance :  flutter run" -ForegroundColor Green
