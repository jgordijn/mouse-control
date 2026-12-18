# Mouse Control

Bedien de cursor op het hoofdscherm van je Mac met één hand. De app start met de camera uit. In de oefenstand beweegt alleen de cursor in het oefenvlak.

[Bekijk de demo van 11 seconden](assets/demo.mp4)

## Eerste keer

1. Open **Mouse Control** in je map **Programma’s**. Kies **Speel demo** om de gebaren zonder camera te bekijken.
2. Kies je camera linksonder. De app kiest eerst de ingebouwde camera als die beschikbaar is.
3. Kies **Start camera** en geef macOS toestemming voor de camera.
4. Houd één hand in beeld. Zorg dat je pols zichtbaar blijft. Beweeg je wijsvinger binnen het gestippelde kader.
5. Klik in het witte oefenvenster. Sleep daarna de bovenbalk naar het vak rechts. Gebruik de ronde pijl om opnieuw te oefenen.
6. Kies **Mac bedienen**. Geef Mouse Control toegang in **Systeeminstellingen → Privacy en beveiliging → Toegankelijkheid**. Kies daarna opnieuw **Mac bedienen**.
7. Open je hand en wijs dan naar de plek waar je de cursor wilt hebben.

**Druk op Control + Option + M (⌃⌥M) om vanuit elke app de bediening en de camera te stoppen.** Deze toets werkt zolang de Mac-bediening actief is. Je kunt ook op het handje in de menubalk klikken. Met **Oefenen** geef je je muis vrij en blijft de camera aan.

## Gebaren

| Doel | Wat je doet |
| --- | --- |
| Rust | Open je hand of haal je hand uit beeld. De cursor blijft staan. |
| Bewegen | Strek je wijsvinger. Houd je middelvinger, ringvinger en pink gebogen. Beweeg je vingertop. |
| Klikken | Wijs even stil. Duw je wijsvinger kort naar de camera en trek hem terug. Houd je duim los. De klik komt op het punt dat je aanwees. |
| Slepen | Wijs naar de bovenbalk. Breng je duim en wijsvinger bij elkaar. Houd ze tegen elkaar terwijl je je hand beweegt. Doe ze uit elkaar om los te laten. |

De demo gebruikt voorbeeldpunten van een hand. De app verwerkt die punten met dezelfde gebarenherkenning als de camera.

## Afstellen

- **De klik blijft uit.** Houd de wijsvinger recht. Duw je hand een klein stukje mee naar de camera. Kies in de oefenstand het schuifregelaarsymbool rechtsboven. Schuif **Klikken** naar **Lichte duw**.
- **De app klikt te snel.** Schuif **Klikken** naar **Stevige duw**. Houd je hand op dezelfde afstand als je alleen de cursor wilt bewegen.
- **De schermrand is lastig te bereiken.** Schuif **Cursor** naar **Kleine beweging**.
- **De cursor stopt.** Houd één hand in beeld. Zorg voor licht op je hand en houd de vingers vrij van je gezicht. Zie je geen camerabeeld, controleer dan **Privacy en beveiliging → Camera**.

Een gewone webcam geeft een plat beeld. De app schat een duw uit de schijnbare lengte van de wijsvinger en de grootte van de hand. Een draai van je hand kan op een duw lijken. Probeer de gevoeligheid eerst in het oefenvlak.

## Privacy en stopgedrag

De app gebruikt AVFoundation, Apple Vision en Core Graphics op de Mac. Hij opent geen microfoon, slaat geen camerabeelden op en verstuurt ze niet. Alleen de twee gevoeligheidsinstellingen blijven bewaard.

Bij twee herkende handen stopt de bediening tot er weer één hand is. Bij verlies van een hand laat de app een sleepactie los na een korte onderbreking. Als de beeldenstroom wegvalt, stopt de Mac-bediening. Je moet die daarna zelf opnieuw inschakelen. Sluiten of de Mac in de sluimerstand zetten stopt de camera.

## Bouwen en testen

Gebruik macOS 14 of hoger met Swift 6 en de macOS SDK. Er zijn geen externe pakketten of modelbestanden nodig.

```sh
swift test
./scripts/build-app.sh --install
open "$HOME/Applications/Mouse Control.app"
```

Zonder `--install` maakt het script alleen de app in `.build`. Het script ondertekent de app lokaal. Stel desgewenst `SIGN_IDENTITY` in voor een eigen codeondertekening. Bij een nieuwe lokale build kan macOS opnieuw om toestemming vragen.

Start de demo met de volgende opdracht.

```sh
open "$HOME/Applications/Mouse Control.app" --args --demo
```

Sluit de app eerst als deze al draait. De tests controleren de gebaren en de volgorde van de muisgebeurtenissen. Ze sturen geen gebeurtenissen naar je bureaublad.

Na het geven van cameratoegang kun je de geïnstalleerde app 30 beelden laten verwerken. Deze controle vraagt geen extra toestemming en bedient de muis niet.

```sh
open -n -g -W --stdout "$PWD/.build/camera-test.txt" "$HOME/Applications/Mouse Control.app" --args --check-camera
cat .build/camera-test.txt
```
