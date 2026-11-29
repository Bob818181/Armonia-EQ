# YARIS FUEL

App nativa macOS (Swift + SwiftUI) per **Toyota Yaris Hybrid 2017 Active**.
Inserisci l'autonomia residua mostrata sul cruscotto e vedi subito **quanti litri** e **quanti euro** servono per il pieno alla stazione **ENI / Enilive di Via Vittorio Veneto 35/A, Bolzano**, con il prezzo ufficiale **Benzina self-service** preso dal MIMIT.

- macOS minimo: **12.0** (testata come destinazione 12.7 Monterey), **Intel x86_64**
- Nessun account, nessuna chiave API, nessun servizio a pagamento
- Dati salvati solo in locale: `~/Library/Application Support/YarisFuel/state.json`

---

## Installazione dal DMG (consigliata)

1. Doppio clic su **Yaris Fuel.dmg**.
2. Trascina **Yaris Fuel** sull'icona **Applications** nella stessa finestra.
3. Primo avvio: in Applicazioni fai **clic destro su Yaris Fuel ▸ Apri ▸ Apri**.
   (L'app non è notarizzata da Apple perché non serve un account sviluppatore a pagamento: macOS lo chiede solo la prima volta.)

`Yaris Fuel.app` e `Yaris Fuel.dmg` vengono generati e verificati automaticamente su un Mac Intel dal workflow `.github/workflows/build.yml` (test, compilazione x86_64 per macOS 12.0, DMG, installazione dal DMG, avvio, riavvio). Il rapporto è nella cartella `verification/`.

## Compilazione manuale (facoltativa)

### 1. Installa gli strumenti di sviluppo Apple (una sola volta)
Apri **Terminale** (Applicazioni ▸ Utility ▸ Terminale) ed esegui:

```bash
xcode-select --install
```

Clicca **Installa** nella finestra che compare (circa 10 minuti). Non serve Xcode completo.
Se compare "command line tools are already installed", sei a posto.

### 2. Crea l'app
Copia la cartella `YarisFuel` sul Mac (es. in Scrivania), poi nel Terminale:

```bash
cd ~/Desktop/YarisFuel
```

```bash
bash build.sh --install
```

Lo script:
1. verifica macOS, SDK e compilatore Swift;
2. compila ed **esegue tutti i test** (se un test fallisce, l'app non viene creata);
3. compila l'app per **x86_64** con destinazione **macOS 12.0**;
4. crea `build/Yaris Fuel.app` con icona e firma ad-hoc;
5. **verifica** che il binario sia Intel e non richieda una versione di macOS successiva alla 12;
6. con `--install` la copia in **Applicazioni**.

### 3. Avvia
Apri **Applicazioni ▸ Yaris Fuel** (o Spotlight: ⌘ Spazio, "Yaris Fuel").
Puoi trascinarla nel Dock per averla sempre a portata di mano.

> Se macOS dovesse mostrare "impossibile aprire l'app": clic destro sull'app ▸ **Apri** ▸ **Apri**. Succede solo con app copiate da un altro Mac; quelle create con `build.sh` sullo stesso Mac si aprono normalmente.

---

## Uso

| Azione | Come |
|---|---|
| Calcolare | Scrivi i km residui (es. `45`): litri e costo si aggiornano mentre scrivi |
| Aggiornare il prezzo | Pulsante ↻ in alto, oppure **⌘R** (avviene anche automaticamente all'avvio) |
| Impostazioni / calibrazione | Pulsante ⚙︎, oppure **⌘,** |

### Formula
```
Consumo        = Σ litri / Σ km di autonomia recuperata × 100
               = (24,260 + 25,370) / (500 + 516) × 100 ≈ 4,885 L/100 km
Litri          = (Autonomia di riferimento − Autonomia attuale) × Consumo / 100
Costo          = Litri × Prezzo ENI self
```
Esempio con 45 km e 1,925 €/L: (613 − 45) × 4,88484 / 100 = **27,75 L** → **53,41 €**.

> Nota: il costo è calcolato dai litri non arrotondati (27,7459 L × 1,925 = 53,411 €) e poi arrotondato al centesimo. Moltiplicando i litri già arrotondati si otterrebbe 27,75 × 1,925 = 53,42 €; il valore "53,39 €" dell'esempio nella specifica deriva da un arrotondamento intermedio.

È una **previsione** basata sull'aumento dell'autonomia indicata dal cruscotto dopo i pieni, non una misura certificata: varia con stile di guida, temperatura e percorso.

### Aggiornare la calibrazione (Impostazioni ▸ Calibrazione)
- **Aggiungi un rifornimento**: dopo un pieno inserisci autonomia prima, litri inseriti, autonomia dopo. Il consumo viene ricalcolato con media ponderata e l'autonomia dopo il pieno diventa il nuovo riferimento (i 613 km attuali non sono una costante).
- **Modifica manuale**: consumo e autonomia di riferimento.
- **Ripristina calibrazione iniziale**: torna ai due rifornimenti di novembre 2026.

Non viene creato alcuno storico dei rifornimenti: si salvano solo i parametri e due totali cumulativi necessari per la media ponderata.

### Messaggi
| Situazione | Cosa mostra l'app |
|---|---|
| Nessuna connessione / MIMIT non risponde | Ultimo prezzo salvato con avviso **NON AGGIORNATO** e il motivo |
| Mai scaricato un prezzo | "— €": costo non calcolato (i litri sì). Nessun prezzo inventato |
| Gestore che non aggiorna il prezzo da > 72 h (configurabile) | Avviso "potrebbe non essere attuale" |
| Autonomia > riferimento (es. 650 km con riferimento 613) | "Stima non applicabile con la calibrazione corrente" |
| Testo non valido (lettere, decimali, negativi) | "Inserisci un numero intero di chilometri" |
| File dati danneggiato o calibrazione mancante | Ripristino della calibrazione iniziale con avviso |

---

## Fonte dei prezzi
Vedi [docs/FONTE_PREZZI.md](docs/FONTE_PREZZI.md).

## Struttura del codice

```
Sources/YarisFuelCore/      logica, senza interfaccia (testabile)
  VehicleProfile.swift        auto e identità della stazione (ID MIMIT 53409 + indirizzo + bandiera)
  Calibration.swift           calibrazione personalizzata e ricalibrazione
  FuelEstimator.swift         motore di calcolo litri/costo
  FuelPrice.swift             modello prezzo e stato di aggiornamento
  MimitPriceService.swift     recupero prezzi MIMIT (API Osservaprezzi + open data CSV)
  AppStateStore.swift         persistenza locale JSON
  YarisFuelError.swift        errori con messaggi in italiano
  ItalianFormat.swift         formattazione/lettura numeri in italiano
Sources/YarisFuelApp/       interfaccia SwiftUI (solo API di macOS 12)
Tests/SelfTest/main.swift   test automatici (eseguiti da build.sh)
Resources/                  Info.plist, icona
build.sh                    compilazione + test + creazione .app + verifiche
```

Per modificare il codice con Xcode: **File ▸ Open…** e scegli `Package.swift`.
