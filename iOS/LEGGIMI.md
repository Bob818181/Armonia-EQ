# Yaris Fuel per iPhone

Versione iOS nativa di Yaris Fuel. **Stessi calcoli e stessi risultati della versione Mac**: il progetto usa direttamente gli stessi file sorgente, senza copie:

| Parte | File (comuni a Mac e iPhone) |
|---|---|
| Motore di calcolo, formule | `../Sources/YarisFuelCore/FuelEstimator.swift` |
| Calibrazione Yaris Hybrid 2017 | `../Sources/YarisFuelCore/Calibration.swift` |
| Prezzo ENI self Via Vittorio Veneto 35/A, MIMIT | `../Sources/YarisFuelCore/MimitPriceService.swift`, `VehicleProfile.swift`, `FuelPrice.swift` |
| Errori, formattazione, persistenza | `YarisFuelError.swift`, `ItalianFormat.swift`, `AppStateStore.swift` |
| Aggiornamenti e impostazioni | `../Sources/YarisFuelApp/FuelViewModel.swift` |

Solo l'interfaccia è specifica per iPhone (`iOS/Sources/`): schermata compatta, impostazioni in un pannello, icona dedicata.

Differenze dovute a iOS (nessuna funzione nuova):
- il prezzo si aggiorna quando apri l'app **o la riporti in primo piano** (su iPhone le app restano sospese), al massimo ogni 10 minuti; si può anche trascinare la schermata verso il basso;
- i dati sono salvati nel contenitore privato dell'app (`Library/Application Support/YarisFuel/state.json`).

## Verifiche automatiche (cartella `verification/`)
Eseguite su un Mac di GitHub con Xcode 16.4 e simulatore iOS 26.2:
- 109/109 test del codice comune su macOS **e dentro il simulatore iOS**;
- app avviata nel simulatore: prezzo MIMIT reale 1,925 €/L, 45 km → 27,75 L → 53,41 €;
- chiusura e riavvio: calibrazione e prezzo conservati; nessun crash;
- screenshot: chiaro, scuro, iPhone più piccolo;
- compilazione per iPhone reale (arm64, iOS 15.0 minimo);
- progetto Xcode in formato 56 / "Xcode 14.0", quindi apribile con Xcode 14.2 su macOS Monterey.

## Installazione su iPhone 13 con iOS aggiornato (iOS 26/27) — metodo consigliato

Xcode 14.2 (l'ultimo per macOS 12 Monterey) installa solo su iPhone fino a iOS 16: con un iPhone 13 aggiornato **non può essere usato**. Si usa quindi l'app già compilata e uno strumento che la firma con il tuo Apple ID gratuito.

App già compilata (non firmata, arm64, iOS 15+):
<https://github.com/Bob818181/Armonia-EQ/raw/yaris-fuel/iOS/build-output/YarisFuel-non-firmata.ipa>

### Con Sideloadly (Mac o PC Windows)
1. Scarica Sideloadly da <https://sideloadly.io>. Il sito non indica chiaramente la versione minima di macOS: se non si avvia su Monterey, usa un PC Windows o un Mac più recente.
2. Collega l'iPhone con il cavo, sbloccalo e tocca **Autorizza** su "Vuoi autorizzare questo computer?".
3. In Sideloadly: trascina `YarisFuel-non-firmata.ipa` nella finestra, inserisci il tuo **Apple ID** e premi **Start**. La password va solo ad Apple per creare il certificato gratuito; se hai l'autenticazione a due fattori ti chiede il codice.
4. Sull'iPhone: **Impostazioni ▸ Generali ▸ VPN e gestione dispositivi** ▸ il tuo Apple ID ▸ **Autorizza**.
5. **Impostazioni ▸ Privacy e sicurezza ▸ Modalità sviluppatore** ▸ attiva, riavvia l'iPhone e conferma.
6. Apri **Yaris Fuel**.

Con l'account gratuito l'app **scade dopo 7 giorni**: ripeti il punto 3 (i dati salvati restano). Sideloadly può farlo anche automaticamente via Wi-Fi se il computer è acceso.

### Alternativa senza scadenza settimanale
Con l'**Apple Developer Program (99 €/anno)** l'app si può distribuire a sé stessi tramite **TestFlight** (validità 90 giorni per build, rinnovabile) e il workflow GitHub può firmarla e caricarla automaticamente, senza bisogno di un Mac recente.

## Installazione con Xcode (solo iPhone con iOS 15 o 16)

### Requisiti
| | |
|---|---|
| iPhone | iOS **15.0 o successivo** |
| Mac | Xcode **14.2** (l'ultimo che funziona su macOS 12 Monterey) |
| Limite di Xcode 14.2 | installa su iPhone con **iOS fino alla 16.x**. Con iOS 17 o successivo serve un Mac con Xcode 15 o successivo (macOS 13.5+), oppure il metodo alternativo sotto |

### Con Xcode (iPhone con iOS 15 o 16)
1. Scarica **Xcode 14.2** da <https://developer.apple.com/download/all/> (accesso con il tuo Apple ID gratuito), estrai il file `.xip` e sposta Xcode in Applicazioni.
2. Apri Xcode ▸ **Settings ▸ Accounts** ▸ **+** ▸ Apple ID: aggiungi il tuo account (diventa il tuo "Personal Team").
3. Apri `iOS/YarisFuel-iOS.xcodeproj`.
4. Seleziona il target **YarisFuel** ▸ **Signing & Capabilities** ▸ **Team**: scegli il tuo *Personal Team*.
   Se Xcode segnala che il Bundle Identifier non è disponibile, cambialo (es. `local.yarisfuel.ios.tuonome`).
5. Collega l'iPhone con il cavo, sbloccalo e conferma "Autorizza questo computer".
6. In alto scegli il tuo iPhone come destinazione e premi **▶︎ Run** (⌘R).
7. Sull'iPhone, la prima volta: **Impostazioni ▸ Generali ▸ VPN e gestione dispositivi** ▸ il tuo Apple ID ▸ **Autorizza**.
   Su iOS 16 abilita anche **Impostazioni ▸ Privacy e sicurezza ▸ Modalità sviluppatore** (richiede riavvio).

Con l'account gratuito Apple fa scadere l'app dopo **7 giorni**: per rinnovarla ricollega l'iPhone e premi di nuovo ▶︎ Run (i dati salvati restano).

### Alternativa (iPhone con iOS 17 o successivo, se non hai un Mac più recente)
`build-output/YarisFuel-non-firmata.ipa` è l'app già compilata per iPhone, non firmata. Uno strumento di installazione che firma con il tuo Apple ID gratuito (ad es. Sideloadly o AltStore) può installarla; anche in questo caso vale la scadenza di 7 giorni. Verifica sul sito dello strumento che supporti il tuo macOS e la tua versione di iOS.
