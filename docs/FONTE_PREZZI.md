# Fonte del prezzo ENI self — verifica del 29/11/2026

## Stazione
Identificata sull'**Osservatorio prezzi carburanti del MIMIT** (Ministero delle Imprese e del Made in Italy), dove i gestori sono obbligati per legge a comunicare i prezzi praticati:

| Campo MIMIT | Valore |
|---|---|
| ID impianto | **53409** |
| Nome | FUEL STATION di De Curtis Mauro & C. S.A.S. |
| Bandiera | AgipEni (ENI / Enilive) |
| Indirizzo | **VIA VITTORIO VENETO 35/A - 39100 BOLZANO (BZ)** |
| Coordinate | 46.50297, 11.32722 |

Prezzi letti il 29/11/2026 (comunicati dal gestore il 27/11/2026):

| Carburante | Modalità | €/L |
|---|---|---|
| **Benzina** | **self** | **1,925** ← usato dall'app |
| Benzina | servito | 2,145 |
| Gasolio | self / servito | 2,205 / 2,425 |
| HVOlution | self / servito | 2,205 / 2,425 |

## Come l'app recupera il prezzo

1. **Fonte primaria — API dell'Osservatorio MIMIT** (`carburanti.mise.gov.it`, la stessa usata dal sito ufficiale "Osservaprezzi carburanti"):
   `GET https://carburanti.mise.gov.it/ospzApi/registry/servicearea/53409`
   La risposta contiene indirizzo, bandiera e, per ogni carburante, `price`, `isSelf` e `insertDate`.
   L'app accetta **solo** la voce `name == "Benzina"` con `isSelf == true`: esclusi servito, premium ("Blue Super", ecc.), diesel e HVO.
2. **Controllo identità a ogni lettura**: l'indirizzo deve contenere "VITTORIO VENETO 35" e "BOLZANO" e la bandiera "ENI"/"AGIP". Se non corrisponde, il prezzo viene scartato.
3. **Se l'ID cambia** (404 o indirizzo diverso): ricerca degli impianti ENI entro 1 km dalle coordinate (`POST /ospzApi/search/zone`) e riconoscimento per indirizzo. Il nuovo ID viene salvato.
4. **Fonte secondaria ufficiale** — solo se il server primario non risponde (errore di rete/server): file open data MIMIT `https://www.mimit.gov.it/images/exportCSV/prezzo_alle_8.csv` (licenza IODL 2.0), righe `idImpianto = 53409`, `descCarburante = Benzina`, `isSelf = 1`. Contiene i prezzi in vigore alle 8:00; l'app indica la fonte usata.
5. Plausibilità: prezzi fuori da 0,80–3,50 €/L vengono scartati.

Se tutto fallisce, l'app mostra l'ultimo prezzo valido salvato, segnalato chiaramente come **NON AGGIORNATO**, con data di comunicazione del gestore e data dell'ultimo aggiornamento. **Nessun prezzo medio nazionale/regionale, nessuna fonte non ufficiale, nessuno scraping di pagine HTML, nessun prezzo inventato.**

## Limiti noti (trasparenza)

- L'API `ospzApi` è quella pubblica usata dal sito ufficiale MIMIT ma **non è documentata formalmente** come API per terzi: il Ministero potrebbe modificarla. Il codice tollera campi aggiuntivi/mancanti; in caso di cambiamenti incompatibili l'app non mostra prezzi errati ma segnala l'errore e passa alla fonte open data.
- Il formato del CSV open data è quello pubblicato da MIMIT (intestazione `idImpianto|descCarburante|prezzo|isSelf|dtComu`, accettato anche il vecchio separatore `;`). Durante lo sviluppo il server `www.mimit.gov.it` non era raggiungibile dall'ambiente di build, quindi questa fonte secondaria è verificata solo con dati di prova costruiti secondo il formato documentato.
- Il prezzo è quello **comunicato dal gestore**: in caso di differenza fa fede il prezzo esposto alla pompa. Se il gestore non aggiorna la comunicazione da oltre 72 ore (configurabile), l'app lo segnala.
