# Mouse Control

Bedien de cursor op het hoofdscherm van je Mac met één hand. De app start met de camera uit. In de oefenstand beweegt alleen de cursor in het oefenvlak.

[Bekijk de demo van 11 seconden](assets/demo.mp4)

## Eerste keer

1. Open **Mouse Control** in je map **Programma’s**. Kies **Speel demo** om de gebaren zonder camera te bekijken.
2. Kies je camera linksonder. De app kiest eerst de ingebouwde camera als die beschikbaar is.
3. Kies **Start camera** en geef macOS toestemming voor de camera.
4. Houd je hand en pols in beeld. Strek alleen je wijsvinger. Beweeg je vingertop binnen het gestippelde kader.
5. Klik in het witte oefenvenster. Sleep daarna de bovenbalk naar het vak rechts. Gebruik de ronde pijl om opnieuw te oefenen.
6. Kies **Mac bedienen**. Volg de [stappen voor je versie van macOS](#toestemming-voor-de-systeemcursor).
7. Open je hand en wijs dan naar de plek waar je de cursor wilt hebben.

**Druk op Control + Option + M (⌃⌥M) om vanuit elke app de bediening en de camera te stoppen.** Deze toets werkt zolang de Mac-bediening actief is. Je kunt ook op het handje in de menubalk klikken. Met **Oefenen** geef je je muis vrij en blijft de camera aan.

## Toestemming voor de systeemcursor

Je kunt **Mac bedienen** ook kiezen als de camera uitstaat. Kies **Open instellingen** in het [venster voor toestemming](assets/muisbediening.png).

Op **macOS 27.3** toont **Accessibility** alleen apps met een speciale status. Zo vind je Mouse Control op een Mac met Engelse menu’s.

1. Ga naar **System Settings → Privacy & Security → System & App Protection Override**. In het Nederlands heet dit **Opheffing systeem- en appbeveiliging**.
2. Klik op **+**. Kies **Mouse Control** onder **Recently Requested**. Staat de app al in de lijst, kies hem dan daar.
3. Kies zelf welke toegang je wilt geven. Met **Choose Apps** beperk je de toegang tot de gekozen apps. De systeemcursor kan dan geblokkeerd blijven. **Override System Protections** geeft de app volledige controle over je Mac en toegang tot je gegevens. De vijf bevestigingen horen bij die ene machtiging. Geef die alleen als je de app vertrouwt. Lees [de uitleg van Apple](https://support.apple.com/en-us/149699).
4. Ga terug naar Mouse Control. Als de app de nieuwe toestemming nog niet ziet, kies dan **Herstart en controleer**. De app controleert de toegang opnieuw. Na een herstart blijven de camera en de muisbediening uit.
5. Zie je **Toestemming voor de systeemcursor is in orde**? Kies dan **Start camera** als de camera uitstaat. Kies daarna **Mac bedienen**. De melding [**Mac actief**](assets/mac-actief.png) bevestigt dat de bediening aanstaat.

![De aanvraag van Mouse Control in het menu onder de plusknop](assets/aanvraag.png)

Op macOS 27.0 tot en met 27.2 heet het paneel **Device Control and Data Access**. Op macOS 26 en ouder heet het **Accessibility**. Schakel Mouse Control daar in. Gebruik **+** om de app toe te voegen als die ontbreekt.

**Zie je nog de knop ‘Controleer opnieuw’ in versie 0.2.0?** Een app die al open was toen je de toegang gaf, kan de oude status blijven tonen. Kies **Sluit**, druk op **⌘Q** en open Mouse Control opnieuw. Kies **Mac bedienen** om de toestemming te controleren. Laat je privacyinstellingen tijdens deze controle ongewijzigd.

## Gebaren

| Doel | Wat je doet |
| --- | --- |
| Rust | Open je hand of haal je hand uit beeld. De cursor blijft staan. |
| Bewegen | Strek je wijsvinger. Houd je middelvinger, ringvinger en pink gebogen. Beweeg je vingertop. |
| Klikken | Wijs stil tot **Klikpunt vast** verschijnt. Duw je wijsvinger kort naar de camera en trek hem terug. Houd je duim los. De cursor blijft op het aangewezen punt staan tijdens de duw en het terugtrekken. |
| Slepen | Wijs naar de bovenbalk. Breng je duim en wijsvinger bij elkaar. Houd ze tegen elkaar terwijl je je hand beweegt. Doe ze uit elkaar om los te laten. |

De app volgt de hand waarmee je als eerste wijst. Komt er een tweede hand in beeld, dan blijft de eerste hand de cursor bedienen. Bij twijfel pauzeert de app. Wil je van hand wisselen, haal dan de eerste hand uit beeld. Open de andere hand en wijs opnieuw.

De demo gebruikt voorbeeldpunten van twee handen. De tweede hand verschijnt aan de rand van het beeld. De app gebruikt dezelfde handselectie en gebarenherkenning als bij de camera.

## Afstellen

- **De klik blijft uit.** Houd de wijsvinger recht. Duw je hand een klein stukje mee naar de camera. Kies in de oefenstand het schuifregelaarsymbool rechtsboven. Schuif **Klikken** naar **Lichte duw**.
- **De app klikt te snel.** Schuif **Klikken** naar **Stevige duw**. Houd je hand op dezelfde afstand als je alleen de cursor wilt bewegen.
- **De schermrand is lastig te bereiken.** Schuif **Cursor** naar **Kleine beweging**.
- **Het klikpunt moet iets opschuiven.** Beweeg je wijsvinger naar het nieuwe punt en houd hem daar even stil. De app herkent een aanhoudende beweging als een correctie.
- **De cursor stopt.** Houd je pols zichtbaar. Zorg voor licht op je hand en houd de vingers vrij van je gezicht. Open je hand en wijs opnieuw. Zie je geen camerabeeld, controleer dan **Privacy en beveiliging → Camera**.

Een gewone webcam geeft een plat beeld. De app schat een duw uit de schijnbare lengte van de wijsvinger en de grootte van de hand. Een draai van je hand kan op een duw lijken. Probeer de gevoeligheid eerst in het oefenvlak.

## Privacy en stopgedrag

De app gebruikt AVFoundation, Apple Vision en Core Graphics op de Mac. Hij opent geen microfoon, slaat geen camerabeelden op en verstuurt ze niet. Alleen de twee gevoeligheidsinstellingen blijven bewaard.

Valt de hand die de cursor bedient kort weg, dan blijft de cursor staan. Blijft de hand weg, dan laat de app een sleepactie los. Als de beeldenstroom wegvalt, stopt de Mac-bediening. Je moet die daarna zelf opnieuw inschakelen. Sluiten of de Mac in de sluimerstand zetten stopt de camera.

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

Zo controleer je de rechten van de geïnstalleerde app zonder toestemming te vragen of de camera te starten.

```sh
open -n -g -W --stdout "$PWD/.build/access.txt" "$HOME/Applications/Mouse Control.app" --args --check-access
cat .build/access.txt
```

Na het geven van cameratoegang kun je de geïnstalleerde app 30 beelden laten verwerken. Deze controle vraagt geen extra toestemming en bedient de muis niet.

```sh
open -n -g -W --stdout "$PWD/.build/camera-test.txt" "$HOME/Applications/Mouse Control.app" --args --check-camera
cat .build/camera-test.txt
```
