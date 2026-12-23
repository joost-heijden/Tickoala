Van 33 schermen en varianten heb ik er 29 geopend met CuaDriver en 4 alleen in de broncode bekeken. Van de 27 bevindingen zijn er 3 kritiek, 10 ernstig, 11 middelzwaar en 3 klein.

# Eén venster voor je hele werkdag

Tickoala voor macOS · Versie 1.10.0 (116) · 23 december 2026 · Product- en gebruiksonderzoek voor Joost

**Ik zou alle losse werkvensters uit Tickoala halen.** De vier hoofdbestemmingen zijn al logisch. Het probleem ontstaat zodra je iets wilt doen met wat je ziet. Je wilt een adres aanvullen bij een factuur, een project bij een klant maken of de uren achter een bedrag bekijken. Dan maakt de gekozen ingang nu uit voor het venster waarin je belandt, welke gegevens je ziet en of je nog terugkomt.

Het meest overtuigende voorbeeld was voor mij de btw-aangifte. Via Instellingen belandde ik in het hoofdvenster en kon ik de factuur achter het bedrag openen. Via de menubalk kreeg ik een los btw-venster met hetzelfde nummer als gewone tekst. **Zelfde taak, zelfde gegevens, andere mogelijkheden.** Eén werkvenster zou dit verschil meteen wegnemen.

**Eerst de veiligheid van het dagelijkse werk.** Bij één factuurnummer zag ik twee bedragen, een inkoopnummer reisde mee naar een andere maand en een onopgeslagen notitie verdween bij een rijwissel. Ook kon ik twee timers tegelijk starten. Losse vensters weghalen helpt pas echt als Tickoala ook onthoudt waaraan je werkte.

> De beoogde ervaring is eenvoudig. Ik zie wat er nu loopt. Ik kan elk bedrag terugvolgen naar de uren en kosten. Als ik onderweg iets corrigeer, kom ik precies terug waar ik was.

[Open de geïllustreerde versie met de schermafbeeldingen](../docs/analyse/Tickoala-UX-review-2026-12-23.html)

## Wat ik zou houden

- **De menubalk als snelste ingang.** Starten, wisselen, pauzeren en stoppen horen bereikbaar te blijven terwijl je in een andere app werkt. De optie om de timer naast het icoon te tonen bestaat al.
- **De vier plekken in de zijbalk.** Vandaag voor werken, Uren voor controleren, Klanten voor afspraken en Facturatie voor afrekenen. Dat onderscheid is duidelijk. Er is geen vijfde dashboard nodig.
- **De tabel naast het bewerkingspaneel.** Op een breed venster zie je het blok én de rest van je dag. Dat is een sterk uitgangspunt voor correcties.
- **De inhoud achter de getallen.** De kostenvoorvertoning per kilometer, de koppeling van btw naar documenten, de uitsplitsing per valuta in de voetregel en de bewaarde factuurversie zijn waardevol. Geef die bestaande functies een duidelijkere plek.
- **De rustige macOS-uitstraling.** Het kleine blauwe koala-icoon, de herkenbare bediening en de eenvoudige tabellen passen bij een app die de hele dag meedraait. Ik zou de actieve timer en uitzonderingen beter laten opvallen en de bedragen leesbaarder maken.

## Het vensterprobleem

Ik heb de vensters bewust laten staan terwijl ik verder werkte. Na acht normale ingangen stonden **Tickoala, Atlas, VAT return, Overview, Expenses, Invoices, Projects en Settings** tegelijk op het bureaublad. CuaDriver telde acht zichtbare vensters in de testinstantie. Het verborgen welkomstvenster is buiten de telling gelaten. Dit was een stresstest, geen telling bij het opstarten.

Daarna opende ik vanuit het klantformulier ook nog het losse klantdetail. De vensterlijst bevatte toen **drie keer Bureau Delta**. Het ging om de hoofdapp op Klanten, de losse klantenlijst en het aparte detail. Zelfs dat laatste detail bood opnieuw *Open in a separate window* aan. Een venster kiezen op titel wordt zo giswerk.

<!-- beeld:drie -->
*Twee van de drie vensters met de titel Bureau Delta. Boven zie je het hoofdvenster op Klanten. Onder staat het losse detail met opnieuw de mogelijkheid om een venster te openen.*

### Welke ingang moet waar uitkomen?

| Ingang | Gezien of vastgesteld | Mijn voorstel |
|---|---|---|
| Menubalk → Open Tickoala | Opent het hoofdvenster | Breng dat ene venster naar voren. Herstel de laatst bezochte plek. |
| Menubalk → Overview and corrections | Los Overview-venster | Ga naar Uren met de laatst gebruikte periode en selectie. |
| Menubalk → Invoices, Expenses of VAT return | Drie eigen vensters | Ga naar het gevraagde onderdeel van Facturatie in hetzelfde venster. |
| Vandaag → Overview of Invoices | Wisselt binnen het hoofdvenster | Behoud die route en gebruik overal dezelfde woorden als in de zijbalk. |
| Vandaag → Manage | Projects, Customers en Expenses gebruiken losse vensters | Laat dit menu vervallen. Geef de rij zelf de passende actie, zoals Project toevoegen of Rit boeken. |
| Uren → Projects | Los projectbeheer met eigen klantkeuze | Open Projecten bij de klant van het geselecteerde blok. Geef een terugactie naar precies dat blok. |
| Factuur → Fill in customer details | Los klantenvenster met de juiste klant | Toon de ontbrekende velden bij de factuur. Na opslaan verschijnt de bijgewerkte controle op dezelfde plek. |
| Klant → Open in a separate window | Extra kopie van het formulier | Verwijder deze actie, ook uit het losse detail. |
| Btw → factuurnummer | De ingebouwde versie opent het document. De losse versie biedt die actie niet. | Toon het document bij de aangifte. Sluiten herstelt kwartaal, tarief, valuta en positie. |
| Instellingen → Manage | Vijf van zes routes verwijzen al naar het hoofdvenster. Projects blijft los. | Laat Manage vervallen zodra alle ingangen dezelfde route gebruiken. |
| ⌘, of tandwiel | Eigen instellingenvenster | Toon voorkeuren op dezelfde plek in het hoofdvenster. Terug brengt je naar je werk met je invoer intact. |
| Dock bij heropenen | De code vraagt om Settings. Dit is niet aangeklikt. | Heropen de laatst gebruikte werkplek. Sluiten van het venster mag de timer laten doorlopen. |
| Eerste gebruik en projectvraag | Aparte venstertypen voor welkom en projectkeuze | Gebruik een eerste stap in Vandaag en een korte projectkeuze bij de timer of in de menubalk. |

**Mijn grens zou één zelfstandig Tickoala-venster zijn.** Een project kiezen kan in een keuzemenu. Een uur aanpassen kan rechts naast de tabel. Een document lezen kan tijdelijk in hetzelfde vlak. Alleen wanneer je echt moet beslissen voordat je verder kunt, zoals bij het weggooien van wijzigingen, past een korte bevestiging aan het huidige venster. De macOS-bestandskiezer mag uiteraard zijn eigen werk blijven doen.

Los vergelijken op twee beeldschermen wordt hiermee minder makkelijk. In deze app weegt dat voor mij minder zwaar dan voorspelbaar terugkomen. Om gegevens naast elkaar te controleren heb je doorgaans genoeg aan een geselecteerde regel links en het document of de berekening rechts. Ik zou zelfs geen instelling ‘Open in nieuw venster’ toevoegen.

## De indeling die ik zou kiezen

| Zijbalk | Eerste vraag | Wat je direct ziet | Wat je pas opent als je het nodig hebt |
|---|---|---|---|
| Vandaag | Waar werk ik aan? | Lopend project, duur, pauze of stop, recent werk, dagtotaal en aandachtspunten | Andere klant kiezen, korte notitie, rit of kosten toevoegen |
| Uren | Klopt mijn tijd? | Periode en filters, lijst met nettoduur en bedrag, totaal | Tijdlijn, grafiek, heatmap en details van één blok |
| Klanten | Wat is afgesproken? | Zoekbare klantenlijst met tarief en actuele projecten | Projecten en budget, afspraken, factuurgegevens en herkenning |
| Facturatie | Wat moet ik nog afhandelen? | Klant en periode, concepten, uitgegeven documenten en afwijkingen | Kosten, btw, details, verzending en betaling |

**Vaste plek onderin.** Een compacte regel met de lopende klant, het project, de verstreken tijd en een pauzeactie. Klikken gaat naar de timer. Daaronder een tandwiel voor voorkeuren. Alleen een teller tonen bij iets waar je daadwerkelijk op kunt handelen, zoals twee overlappende blokken.

**Binnen Facturatie** houd ik Facturen, Kosten en Btw als drie gelijkwaardige onderdelen. Ik zou ‘Kosten’ via Vandaag en de menubalk direct bereikbaar maken. Een eigen vijfde zijbalkitem loont pas als kosten invoeren vrijwel dagelijks een zelfstandige taak is. De extra ingang kan nu al zonder een tweede kostenoverzicht.

**Navigatie met geheugen.** Rechtstreeks op Uren klikken mag je vorige week, klant en filters herstellen. Klikken op ‘Vandaag 0:45’ is een gerichte opdracht en moet de dag van die klant tonen. Bewaar de vorige selectie apart. Terug, bijvoorbeeld met ⌘[, herstelt de oorspronkelijke lijst, filters, selectie, scrollpositie en toetsenbordfocus. Een expliciete klik op een klantbedrag mag nooit ongemerkt de klant in een andere taak wijzigen.

**Voorkeuren.** Algemeen voor opstarten, menubalk en updates. Registratie voor herkenning, werkdag, inactiviteit, tags, doelen en vrije dagen. Factuurgegevens voor eigen bedrijfsgegevens, nummering en e-mail. Zet standaarden hier en uitzonderingen bij de klant. De uitleg over waar alle andere tabbladen voor zijn, kan dan vervallen.


## De 27 bevindingen

De volgorde weegt mogelijke schade, bereik en herstelbaarheid mee. De ernst is mijn inschatting van de gevolgen voor de gebruiker. **Gemeten** betekent dat de bediening, tekst, positie of uitvoer in een test is vastgelegd. **Uit code** beschrijft een risico dat ik niet in de app heb uitgevoerd. **Beoordeling** is mijn interpretatie van de zichtbare interface. De regelcodes verwijzen naar de gebruikte Better Design-richtlijnen. Alle genoemde klanten en documenten zijn fictief.

### Kritiek

#### K1 · Eén factuurnummer toont twee bedragen

Gemeten · Facturen, Kosten, Historie en Btw · `rule/consistent-displayed-state`

Atlas werkte in november 7 uur. Na 30 minuten pauze bleef 6:30 tegen €100 over. Inclusief de treinkaart van €13,50 kwam dat uit op **€663,50 excl. btw en €802,84 incl. btw**. Voor die factuur is QA-0001 uitgegeven. Vervolgens voegde ik in de testgegevens €100 aan materiaal toe.

| Wat ik daarna bekeek | Excl. btw | Btw | Incl. btw |
|---|---:|---:|---:|
| Actuele kaart met het opschrift Invoice QA-0001 | €763,50 | €160,34 | **€923,84** |
| Het bewaarde document QA-0001 | €663,50 | €139,34 | **€802,84** |
| Nog te behandelen verschil | €100,00 | €21,00 | **€121,00** |

Historie, openstaand saldo, het document achter de btw-aangifte en het opnieuw geëxporteerde UBL-bestand steunden de oorspronkelijke uitkomst. De twee UBL-bestanden waren byte voor byte gelijk. Dat is een sterk punt. Het probleem zit in wat je vóór export of verzending denkt te gaan leveren. In Kosten kregen de treinkaart én het nagekomen materiaal bovendien een groene vink met de uitleg *Added to the invoice*. De code gebruikt daarvoor de keuze of de kosten doorberekend mogen worden.

**Voorstel.** Toon bij QA-0001 altijd €802,84 en zet er apart ‘Na uitgifte toegevoegd · €121,00 incl. btw’ bij, met een actie om de bedragen te vergelijken en de nagekomen post af te handelen.

**Zo toets je het.** Geef een testfactuur uit, voeg een kost toe en controleer de lijst, de documentweergave, de kostenstatus, btw en herexport. Elk scherm met het nummer noemt dezelfde €802,84. Alleen de aparte wijziging toont €121,00.

<!-- beeld:factuur -->
*De factuurkaart bovenaan en de historieregel onderaan zijn uitsneden uit één en hetzelfde scherm. De rode markering is voor deze analyse toegevoegd.*

#### K2 · Een inkoopnummer verhuist naar de volgende maand en verdwijnt daarna

Gemeten · Facturen en Kosten · `rule/walk-the-flow-twice`

Ik vulde bij Bureau Delta in november **PO-NOV-482** in, ging naar december en zag daar hetzelfde nummer. Daarna koos ik Kosten en ging terug naar Facturen. Het veld in december was weer leeg. Ik heb geen factuur met dit nummer verstuurd. De tijdelijke waarde hoort in de code bij de klant, terwijl je hem invoert bij een factuur voor een bepaalde periode.

**Voorstel.** Bewaar een concept per klant én volledige periode, bewaar een algemeen klantkenmerk afzonderlijk en laat zien waar een vooringevulde waarde vandaan komt.

**Zo toets je het.** Geef november en december verschillende nummers, wissel tweemaal van maand en onderdeel en open beide opnieuw. Controleer ook ontvanger en bijlagekeuzes, die vergelijkbare tijdelijke opslag gebruiken.

<!-- beeld:po -->
*Van boven naar beneden staan hier november, december en december na een bezoek aan Kosten. Alleen het eerste nummer heb ik zelf ingevuld.*

#### K3 · Een rijwissel gooit de bewerkte notitie weg

Gemeten · Uren, bewerkingspaneel · `rule/every-action-has-its-states`

Ik maakte van ‘Voorbereiden’ de tekst **‘Voorbereiden concept’**, klikte op een ander blok en keerde terug. Het laatste woord was zonder melding verdwenen. De eerder opgeslagen tekst bleef staan. In het klantformulier worden wijzigingen direct verwerkt, terwijl dit paneel een expliciete Save-knop heeft. Het kilometertarief boven Kosten reageert in de code op bevestiging met Enter.

**Voorstel.** Laat notities en tags veilig als concept bestaan bij elke navigatiestap, geef een zichtbare bewaarstatus en vraag bij risicovolle wijzigingen aan tijd of geld expliciet om Opslaan, Verwerpen of Verder bewerken.

**Zo toets je het.** Herhaal dit met muis, pijltjestoetsen, een ander tabblad, Escape en venster sluiten. Nieuwe invoer is bewaard of er is een bewuste keuze gemaakt. Bij ongeldige invoer blijft het concept beschikbaar.

<!-- beeld:notitie -->
*Links staat de aangepaste notitie, rechts dezelfde regel nadat ik even een ander blok had geselecteerd.*

### Ernstig

#### E1 · De gekozen ingang bepaalt het venster en de functies

Gemeten · Menubalk, Vandaag, Uren, Klanten, Facturatie en Instellingen · `rule/named-record-links-to-its-page`

De acht gelijktijdige vensters zijn het zichtbare deel. De btw-route laat de functionele kosten zien. Een klik op het factuurnummer werkte in het hoofdvenster en had in het losse venster geen effect. Dezelfde keuzes komen terug in de menubalk, de zijbalk, de onderkant van Vandaag en het tabblad Manage. In de bron staan dertien vensterdefinities, inclusief welkom en hulpschermen.

**Voorstel.** Laat iedere ingang het ene werkvenster naar de juiste bestemming, klant, periode en selectie brengen en verwijder de dubbele werkvensters en het tabblad Manage.

**Zo toets je het.** Open de acht ingangen uit de venstertest en herhaal de route in omgekeerde volgorde. Er blijft één zelfstandig werkvenster, ook als je ⌘O, ⌘I of het Dock gebruikt. Een factuurnummer werkt vanaf iedere ingang hetzelfde.

#### E2 · Snel starten kan ongemerkt twee klanten tegelijk laten lopen

Gemeten · Vandaag, snelstart en timerstatus · `rule/consistent-displayed-state`

Ik startte Atlas en koos daarna Bureau Delta onder *Start again*. Beide klanten kregen **Working**, ieder met Pauze en Stop. De testdatabase en de statusopdracht bevestigden twee open registraties. Ik heb beide gestopt. De status linksonder zei alleen *Working*. Zo kun je denken dat je bent overgestapt terwijl de eerste teller doorloopt.

**Voorstel.** Maak ‘Wissel naar Bureau Delta’ de standaardactie, stop en start op hetzelfde tijdstip en geef direct Ongedaan maken. Bied parallel registreren alleen als expliciete actie aan wanneer dat een echte behoefte is.

**Zo toets je het.** Start A, kies B via iedere snelstart en controleer eindtijd A = begintijd B. Bij een bewuste uitzondering moet ‘2 timers actief’ vanuit elk onderdeel bereikbaar zijn. Een automatische detectie tijdens handmatig werk mag geen onzichtbare tweede timer starten.

<!-- beeld:timers -->
*Atlas en Bureau Delta staan tegelijk op Working. Twee afzonderlijke sets Pause en Stop bevestigen dat het om twee actieve registraties gaat.*

#### E3 · Eén dag heeft drie verklaringen voor de gewerkte tijd

Gemeten · Uren, bewerkingspaneel, grafiek en uitsplitsingen · `rule/consistent-displayed-state`

Op 22 december werkte Atlas van 08:00 tot 15:00. De tabel en voetregel gaven **6:30 en €650** na automatische pauze. Rechts stond **Duration 7:00** met *Break recorded* uit. De grafiek ging voor die dag uit van de volle zeven uur, wat bij dit tarief €700 is. Ook het project onder de tabel vermeldde 7:00. Een automatische pauze en een handmatig ingevulde pauze zijn technisch verschillend. Als gebruiker moet je de uitkomst nu zelf verklaren.

De grafiek neemt volgens de bron alleen werkblokken mee. In de Atlas-week stond daarnaast 49 minuten reistijd ter waarde van €40,83. De voetregel telt die wel mee. Zo kunnen twee verschillen elkaar deels opheffen, waardoor de afwijking nauwelijks opvalt.

**Voorstel.** Gebruik standaard dezelfde netto-uren in tabel, grafiek en detail en maak de berekening aanklikbaar als ‘7:00 aanwezig − 0:30 automatische pauze = 6:30 netto’. Toon reistijd, afronding en facturabele tijd op aparte benoemde regels.

**Zo toets je het.** Vergelijk een dag met één blok, een dag met meerdere blokken, handmatige pauze en reistijd. De dagpauze wordt maar één keer toegepast. Elke afwijking tussen netto en te factureren tijd is te herleiden.

<!-- beeld:pauze -->
*Dezelfde selectie op 22 december. Links staan de tijd en pauze uit de rij, rechts de onderkant van het bewerkingspaneel. Daaronder staan de totalen.*

#### E4 · Een onzichtbaar tagfilter maakt een gevulde maand leeg

Gemeten · Uren, filters en totalen · `rule/selection-changes-visible-content`

Kies december, klant Atlas, tag ‘overleg’ en wissel naar Zuid. Zuid heeft geen tags. De tagkeuze verdween en **0:00** bleef staan, ook na wachten. Terug bij Atlas stond ‘overleg’ nog aan. Na wissen bij Atlas en opnieuw kiezen van Zuid verscheen **1:30 en $180**. Er waren geen uren verwijderd.

**Voorstel.** Laat elk actief filter altijd zichtbaar en verwijderbaar, toon bij een lege selectie ‘Geen uren met tag overleg’ en geef direct ‘Wis filters’. Werk resultaten bij zodra de selectie verandert.

**Zo toets je het.** Een gebruiker moet de 1:30 terug kunnen halen zonder eerst de vorige klant terug te zoeken. Bekijk ook de export met hetzelfde filter.

<!-- beeld:filter -->
*Dezelfde klant en decembermaand, met bovenaan de verborgen beperking en onderaan de herstelde registratie. Het filter is in beide beelden afwezig.*

#### E5 · Het archief laat een andere, actieve klant bewerken

Gemeten · Ingebouwde en losse klantenlijst · `rule/selection-changes-visible-content`

Na Active → Archived zag ik links alleen **Archief**. Rechts bleven naam, tarief en andere velden van een actieve klant staan, onder meer Stichting voor Ontwerp en Gebiedsontwikkeling. Ook in het losse venster zag ik die mismatch. Bij latere controles stond er weer Atlas. Ik heb de getoonde gegevens niet gewijzigd. Omdat wijzigingen automatisch worden verwerkt, is de kans op een onbedoelde wijziging hier extra relevant.

**Voorstel.** Beperk het detail altijd tot de zichtbare selectie, toon bij een lege selectie een neutrale uitnodiging en laat het archief standaard alleen lezen met één duidelijke actie ‘Heractiveer’.

**Zo toets je het.** Wissel van actief naar archief en terug, selecteer een archiefklant, wacht op automatisch verversen en controleer dat lijst, titel, formulier en bewerkbaarheid dezelfde klant volgen.

<!-- beeld:archief -->
*De lijst staat op Archived met alleen Archief. Het naamveld rechts toont een andere klant.*

#### E6 · ‘Vandaag’ opent een week en een oud tijdvak stelt vandaag voor

Gemeten · Vandaag, Uren en Blok toevoegen · `rule/control-sits-with-its-target`

Na het bekijken van Week klikte ik bij Atlas op **Today 0:45**. Ik kreeg 21–27 december met **9:10**. Toen ik daarna in de periode 14–20 december een blok wilde toevoegen, stond het formulier op **23 december van 09:00 tot 17:00**. Ook op de specifieke dag 15 december kreeg ik de 23e voorgesteld. Ik heb het formulier geannuleerd.

**Voorstel.** Open vanuit een dagtotaal altijd de betreffende dag, klant en relevante blokken. Neem bij toevoegen de gekozen dag over en vraag binnen een week zonder selectie eerst om een dag uit die week.

**Zo toets je het.** Begin op Maand met een afwijkende tag. Klik het dagtotaal en vergelijk beide totalen. Een nieuw blok in het verleden moet na bewaren meteen zichtbaar zijn in de getoonde periode.

<!-- beeld:datum -->
*Links de gekozen week, rechts de voorgestelde start en eindtijd buiten die week.*

#### E7 · Een blok selecteren duwt de bediening over de zijbalk

Gemeten · Uren en los Kosten-venster · `rule/no-unintended-overflow` · `rule/table-fits-its-column`

Met tags en doelen aan, Week geselecteerd en het detail rechts geopend schoof op **1100 × 612 en 1180 × 760 punten** de vorige-periodeknop over de zijbalk. De tabel begon te ver naar links en de prullenbak stond boven op ‘Block 4’. Het bleef zo na wachten. 1180 × 760 is juist de ingestelde openingsmaat. Op 1440 × 840 was er meer ruimte. Bij het losse kostenvenster van 820 punten verschenen potlood en prullenbak pas na horizontaal scrollen.

**Voorstel.** Laat de werkbalk teruglopen naar twee regels zodra het detail opent. Behoud periode, klant, actieve filters en toevoegen. Verplaats secundaire kolommen naar het detail en geef dat een zichtbare sluitknop. Laat horizontaal scrollen binnen de tabel plaatsvinden.

**Zo toets je het.** Controleer alle drie de maten met lange klantnamen, tags, doelen en detail open én dicht. Geen knop raakt de zijbalk of een kop. Houd de geselecteerde rij in beeld bij openen en sluiten.

<!-- beeld:breedte -->
*Op 1180 punten raken zowel de navigatie links als de kop van het bewerkingspaneel rechts de werkbalk. Beide plekken zijn gemarkeerd.*

#### E8 · De bedragengrafiek zet eurotekens bij dollars

Gemeten · Uren, grafiek en valutafilter · `rule/numbers-carry-a-unit`

Met alleen Zuid geselecteerd stond in de voetregel **$180**. De verticale as was in euro's verdeeld. Met euro- en dollarklanten samen splitste de voetregel de bedragen keurig uit en gebruikte de grafiek één valuta-as. De bron bepaalt de as mede vanuit de elders gekozen klant. De omgerekende waarde van $180 is niet vastgesteld.

**Voorstel.** Bepaal de valuta vanuit de getoonde regels. Toon bij meerdere munten afzonderlijke reeksen met eigen assen of laat één munt kiezen. Tel de bedragen nooit zonder expliciete wisselkoers bij elkaar op.

**Zo toets je het.** Kies achtereenvolgens alleen USD, alleen EUR en beide. Controleer per geval de as, het bedrag bij een datapunt, de legenda, de voetregel en de selectie na een klantwissel elders.

<!-- beeld:munt -->
*De euro-as en de dollarvoetregel horen in deze opname bij dezelfde keuze voor Zuid.*

#### E9 · Een historische urenbijlage kan van de factuur afwijken

Uit code · Historie, CSV-export en opnieuw verzenden · `rule/consistent-displayed-state`

Voor de urenpagina’s van de factuur wordt een bewaarde urenstaat gebruikt als die beschikbaar is. De losse CSV in de historie en de CSV-bijlage bij het verzenden worden opgebouwd uit de dan aanwezige uren van die periode. Na een correctie kunnen de bijlagen dus uiteenlopen. Ik heb geen e-mail verstuurd en deze afwijking niet met een ontvanger getest.

**Voorstel.** Genereer alle originele bijlagen uit dezelfde bewaarde gegevens en bied een actuele urenexport afzonderlijk en ondubbelzinnig benoemd aan.

**Zo toets je het.** Wijzig na uitgifte één uur in een testomgeving en vergelijk de oorspronkelijke urenstaat, historische CSV en bijlagen van een lokaal opgevangen testbericht.

#### E10 · Factuurperioden met dezelfde start kunnen door elkaar lopen

Uit code · Facturen per week, twee weken en maand · `rule/walk-the-flow-twice`

De zoekopdracht voor een bestaand factuurnummer gebruikt klant en begindatum. De einddatum ontbreekt. Een week en twee weken die op dezelfde maandag beginnen kunnen zo naar hetzelfde document verwijzen. Een bestaande factuur mag een tweede uitgifte juist blokkeren. Het risico is dat het venster de nieuw gekozen periode laat zien terwijl het gevonden document een andere einddatum heeft.

**Voorstel.** Vergelijk de volledige periode met uitgegeven documenten en leg een eventuele overlap uit vóór export. Voorkom dubbel factureren ook als de startdatums verschillen.

**Zo toets je het.** Gebruik 7–13 en 7–20 december en daarna een deels overlappende periode. Het oorspronkelijke document houdt zijn eigen datums en de gebruiker ziet precies welke dagen al zijn gefactureerd.


### Middelzwaar

#### M1 · De eerste klant is nog geen eerste werkdag

Gemeten · Welkom, klant aanmaken, projecten en Vandaag · `rule/first-run-builds-not-tours`

Via *Add your first customer* kon ik Studio Maan aanmaken met €95,50 per uur. Daarna belandde ik bovenaan een lang klantformulier. Pas na factuurgegevens, regels, vaste vergoeding, netwerken en locatie kwam Projecten. Ik maakte project M01 aan. Op die plek ontbrak ‘Start nu’. Ik ging via de menubalk naar Open Tickoala. De welkomsttekst belooft juist automatisch starten, terwijl handmatig beginnen ook een normale keuze is.

**Voorstel.** Vraag eerst ‘Handmatig starten’ of ‘Automatisch herkennen’. Vraag klant en eerste project bij elkaar, maak tarief optioneel en eindig met ‘Start M01’ of ‘Test herkenning’. Een klant met alleen een vaste vergoeding mag zonder project klaar zijn. Controleer bij een lege installatie of de eerste tijdregistratie lukt zonder de menubalk te hoeven terugzoeken.

<!-- beeld:eerste -->
*Na het aanmaken van het eerste project sta je onderaan de klantgegevens, vlak bij de verwijderactie. De logische volgende stap is hier starten.*

#### M2 · De menubalk wordt een tweede klantenoverzicht

Gemeten · Menubalk en Vandaag · `rule/frequent-actions-stay-visible`

Bij vijf actieve klanten, doelen en een openstaande factuur verscheen een scrollpijl onder VAT return. Instellingen stond buiten beeld. Voor vrijwel elke klant herhaalt het menu status, dag, week, projectkeuze en startknop. De snelste bediening wordt daardoor trager naarmate je meer klanten hebt.

**Voorstel.** Zet lopend werk, Pauze/Stop, maximaal drie recente combinaties en ‘Andere klant of project…’ bovenaan. Toon daarna alleen relevante waarschuwingen, Open Tickoala en Instellingen. Verplaats import en reservekopieën naar de gewone appmenu’s of voorkeuren. Controleer met één, vijf en twintig klanten of Stop en Open Tickoala op dezelfde plek blijven.

#### M3 · Vandaag benadrukt stilstaande klanten even sterk als lopend werk

Beoordeling · Vandaag, zijbalk en pauze · `rule/one-primary-task-per-view`

Op een klein venster zag ik de koala, versie, snelstart, meerdere even zware grijze klantvlakken en een knoppenbalk onderin. De actieve klant krijgt vooral een andere stip en tekst. Een klant zonder actief project heeft een uitgeschakelde Start-knop. Tijdens pauze zag ik alleen Resume. Een lopende combinatie bleef tussen de recente starts staan.

**Voorstel.** Geef de actieve timer de bovenste regel, met project, grote vaste cijfers en één compacte rij acties. Bied bij pauze ook ‘Werkdag beëindigen’ aan. Geef een klant zonder project ‘Maak project’ of verberg hem uit de startlijst als hij alleen een vaste vergoeding heeft. Laat de rest compacter volgen met zoeken en recente projecten.

<!-- beeld:vandaag -->
*Vandaag bij vijf actieve klanten op het kleinere venster. Een groot deel van de ruimte gaat naar herhaalde bediening per klant.*

#### M4 · Klant, projectbudget en pauzeafspraak staan verspreid

Gemeten · Klanten, Projecten en Instellingen → Werkdag · `rule/control-sits-with-its-target`

Je kunt bij een klant al een project toevoegen en actief maken. Budget en uitgebreider beheer zitten in Projects. De pauzeregel per klant zit onder Werkdag, tussen algemene werktijden, doelen, tags en vrije dagen. Ook het kilometertarief is elders te vinden. Een nieuwe klant goed instellen vraagt kennis van de hele app.

**Voorstel.** Geef elke klant een compact overzicht met actieve projecten en budget, een deel Afspraken voor tarieven, reistijd, kilometers, afronding en pauze, een deel Factuurgegevens en een deel Herkenning. Een link vanuit Uren moet direct het juiste project openen. Controleer of een nieuw project inclusief budget vanaf de klant kan worden afgerond.

#### M5 · Een correctie onderbreekt de factuurcontrole

Gemeten · Btw, Facturen en Klanten · `rule/named-record-links-to-its-page`

Na filteren op 21% en het openen van QA-0001 kwam ik na Close bij Facturen uit. Terug in Btw was de filterkeuze weg. Bij een onvolledig adres bracht *Fill in customer details* me wel bij de juiste klant, maar in het volledige klantenformulier. Ik moest onthouden welk veld de factuur tegenhield.

**Voorstel.** Behoud de bron achter elk detail. Bied ‘Terug naar btw · 21%’ aan en zet de cursor direct in het ontbrekende adresveld. Na herstel verschijnt de factuur weer met dezelfde periode, ontvanger, inkoopnummer en bijlagekeuzes.

#### M6 · Het scherm verklaart een periode te vroeg verzendklaar

Gemeten · Facturen, controles en verzendknop · `rule/semantic-status-and-clear-selection`

In december stond bovenaan *This month so far, ready to send.* Tegelijkertijd vroegen twee klanten om een adres en waren de verzendknoppen uitgeschakeld. De testomgeving had geen werkende mailconfiguratie. Onderaan stond het openstaande bedrag. Het verschil tussen een onvolledig document en een niet ingestelde verzendroute bleef daardoor onduidelijk.

**Voorstel.** Toon de periode feitelijk, tel ontbrekende gegevens per klant en toon een aparte verzendvoorwaarde. Bijvoorbeeld ‘2 klanten missen een adres’ en ‘E-mail nog niet ingesteld · Configureer’. Laat export beschikbaar als de factuur zelf compleet is. Controleer ook een lege periode, een volledig geldige en een met deels geldige klanten.

#### M7 · Een lange lijst factuurformulieren maakt de uitzondering moeilijk vindbaar

Beoordeling · Facturen, historie en vaste vergoedingen · `rule/dense-page-keeps-hierarchy`

Per klant zie je steeds exporteren, ontvanger, inkoopnummer, twee bijlagekeuzes, een verzendknop en een samengeperste berekening. Historie volgt pas daaronder. Kade krijgt bij een vaste vergoeding ‘0.00 h worked’, ‘no rate’ en €302,50 als totaal. Waar de €250 exclusief btw vandaan komt, is op die kaart niet zichtbaar. De omschrijving wordt in de bron pas bij meerdere regels getoond.

**Voorstel.** Maak een scanbare lijst met klant, periode, status, totaal en eerstvolgende actie. Open alleen voor de geselecteerde klant de specificatie en verzending. Toon bij Kade direct ‘Vaste vergoeding €250 + btw €52,50’. Geef Historie een vaste ingang naast Te behandelen, zodat die ook bij twintig klanten bereikbaar blijft.

#### M8 · Kosten invoeren mist context en een bruikbare foutmelding

Gemeten · Kosten, uitgave en kilometers · `rule/error-says-what-and-next`

Het standaardtarief van €0,23 per km en het berekende bedrag zijn handig. De klantnaam ontbreekt in het invoerformulier. Ik typte ‘abc’ bij kilometers en drukte op Tab. De tekst bleef staan met een berekend bedrag van €0,00 en een uitgeschakelde knop zonder veldmelding. De omschrijving was ook leeg, dus de knopstatus alleen bewijst de oorzaak niet. Escape sloot het formulier.

**Voorstel.** Gebruik ‘Rit voor Atlas’, vul de datum van de gekozen werkdag in en zet ‘Vul een afstand groter dan 0 in’ direct bij het veld. Bied bij een reisblok ‘Voeg kilometers toe’ met klant en ritdatum overgenomen. Houd reistijd en kilometervergoeding afzonderlijk controleerbaar.

#### M9 · Je persoonlijke doel verandert als je één klant bekijkt

Gemeten · Uren, weekdoel, projecten en tags · `rule/numbers-carry-a-reference`

Mijn weekdoel verschoof van **12:15 van 32:00 · 38%** naar **9:10 van 32:00 · 29%** toen ik Atlas bekeek. De noemer bleef mijn hele werkweek. Bij dezelfde blokken kunnen meerdere tags voorkomen. De uren per tag zijn dan geen optelbare verdeling. Onderin worden bovendien slechts de eerste vier projecten en vijf tags getoond.

**Voorstel.** Houd ‘Mijn week’ over alle klanten stabiel en zet ‘Binnen selectie 9:10’ apart. Benoem bij tags dat ze kunnen overlappen. Maak afgekorte lijsten zichtbaar met ‘Toon alle projecten’ en laat uren per project doorlinken naar de betreffende blokken.

#### M10 · De vier urenweergaven helpen nog te weinig bij het onderzoeken van een afwijking

Beoordeling · Tabel, tijdlijn, grafiek en heatmap · `rule/visuals-over-tooltips`

De vier weergaven zijn nuttig, maar zitten in een smalle groep pictogrammen. Op de tijdlijn worden de teksten op korte balkjes snel afgesneden. De heatmap gebruikt maar een klein deel van het vlak en de legenda staat op grote afstand. Een lege week kreeg in de tabel vooral veel lege strepen. Een gebruiker moet zelf bedenken hoe hij van patroon naar de onderliggende tijdregels komt.

**Voorstel.** Houd Tabel en Tijdlijn direct bereikbaar. Groepeer Grafiek en Werkpatroon als analyseweergaven met begrijpelijke namen. Laat een klik op een staaf of cel de bijbehorende blokken tonen met een terugactie. Toon bij een lege week de periode en ‘Blok toevoegen’, bij een leeg filter ‘Wis filters’. De sleepbediening is niet getest.

<!-- beeld:analyse -->
*De tijdlijn en het werkpatroon bij dezelfde weekselectie. De lege ruimte helpt weinig bij het terugvinden van een onderliggend blok.*

#### M11 · De waarschuwing heeft minder contrast dan de gewone knoppen

Gemeten · Facturen, lichte weergave · `rule/contrast-4-5-to-1`

In een opname op dubbele resolutie mat ik voor de oranje adreswaarschuwing ongeveer **2,12 op 1** (#FF8D29 op #F5F5F5). De grijze bedragenregel kwam uit op **3,88 op 1** en de kleine periodezin op **3,95 op 1**. Donkere tekst in Export en Fill in customer details kwam rond **15,13 op 1** uit. Dit zijn pixelsteekproeven uit de weergave, met sRGB als aanname. Er is geen volledige toegankelijkheidsmeting uitgevoerd.

**Voorstel.** Zet de oorzaak in gewone, goed leesbare tekst en gebruik oranje voor het waarschuwingssymbool. Geef bedragen een eigen uitgelijnde kolom. Controleer de echte tekstkleuren opnieuw met een streefwaarde van minstens 4,5 op 1 voor normale tekst, ook in donkere modus en met verhoogd contrast.

<!-- beeld:contrast -->
*De melding bij een ontbrekend adres. Het symbool én de volledige tekst krijgen hetzelfde lichte oranje.*

### Klein

#### L1 · Een tariefeenheid valt in drie stukken

Gemeten · Nieuwe klant · `rule/line-breaks-keep-phrases`

‘Per hour’ brak rechts van tarief en valutakeuze over drie regels af. **Voorstel.** Gebruik het veldlabel ‘Uurtarief’ en laat alleen bedrag en valuta naast elkaar staan. Controleer het langste valutalabel en een grotere tekstinstelling.

<!-- beeld:tarief -->
*De rechterrand van het tariefveld in het venster voor een nieuwe klant.*

#### L2 · Dezelfde functies hebben meerdere namen

Beoordeling · Menubalk, Vandaag, Klanten en Facturatie · `rule/short-specific-ui-copy`

Hours, Overview en Overview and corrections beschrijven hetzelfde werkgebied. Costs en Expenses wisselen elkaar af. In de klantinstellingen staat zelfs de terminalopdracht `tickoala retainer render-invoices`, terwijl de vaste vergoeding in dit scenario gewoon in Facturen verscheen.

**Voorstel.** Gebruik overal dezelfde namen. In een Nederlandse versie zou ik kiezen voor Vandaag, Uren, Klanten, Facturatie, Kosten en Btw. Houd technische opdrachten in de handleiding. Stem datums en eurobedragen af op de ingestelde taal en regio. Dit advies vereist geen taalwissel voor huidige gebruikers.

#### L3 · ‘De nieuwste versie’ kan ook ‘niet gecontroleerd’ betekenen

Uit code · Instellingen → Updates · `rule/consistent-displayed-state`

De testsessie startte met de automatische controle uit. De app meldde toch *You are on the latest version.* De tekst verschijnt zodra er geen nieuwere versie bekend is. Ik heb niet vastgesteld of er daadwerkelijk een nieuwere versie bestond.

**Voorstel.** Maak onderscheid tussen ‘Nog niet gecontroleerd’, ‘Laatst gecontroleerd op …’, ‘Controle mislukt’ en een echt beschikbare update. Bied handmatig controleren aan.


## Zo zou de werkdag aanvoelen

### Beginnen en wisselen

1. Open Tickoala vanuit de menubalk. Zonder lopende timer staat het meest recente project bovenaan met één startactie. Een klant zonder project biedt meteen een oplossing.
2. Bij het starten verandert die plek in ‘Atlas · Ontwerp’ met de verstreken tijd, een notitieveld en Pauze en Stop. Dezelfde registratie staat compact onderin de zijbalk en in de menubalk.
3. Je kiest Bureau Delta. De knop kondigt ‘Wissel naar Onderzoek’ aan. Daarna kun je direct ongedaan maken. Als je pauzeert en besluit voor vandaag klaar te zijn, hoef je geen extra stukje tijd te starten.
4. Wanneer automatische herkenning een klant voorstelt, laat de app zien waarom en sinds wanneer. Bij twijfel kun je de voorgestelde starttijd en het project aanpassen. Dit is een ontwerpvoorstel. Automatische herkenning is niet met een echt netwerk getest.

### Terugkijken en corrigeren

1. Klik op je dagtotaal. Uren opent met deze dag en dezelfde klant. De kop zegt bijvoorbeeld ‘Dinsdag 22 december · Atlas’.
2. Links zie je de dag en projectregels. Rechts staat bij de gekozen regel de berekening van bruto naar netto, met de automatische pauze apart van een zelf geregistreerde pauze.
3. Een wijziging laat het effect zien op netto tijd en te factureren bedrag. Verander je een eerder gefactureerde periode, dan verschijnt vóór het bewaren een verwijzing naar het oorspronkelijke document en de verwachte afwijking.
4. Ga terug naar Vandaag. Het totaal is bijgewerkt. De actieve timer en het recent gebruikte project blijven staan.

### Van klantafspraak tot betaling

1. Open Atlas bij Klanten en zie actieve projecten, resterend budget, tarief, pauze en de eerstvolgende factuurperiode. Een klik op een budget opent de uren van dat project.
2. Kies bij een werkdag ‘Rit toevoegen’. Klant en datum zijn ingevuld. Tickoala toont het kilometertarief, het berekende bedrag en de vraag of de rit doorberekend wordt.
3. Open Facturatie. De lijst onderscheidt ‘Nog te controleren’, ‘Gereed’ en ‘Uitgegeven’. Bij een klant met een ontbrekend adres herstel je alleen dat veld en ga je verder waar je was.
4. Lees vóór uitgifte de periode, onderdelen en het totaal. Een voorvertoning krijgt geen definitief nummer. Uitgeven, e-mail verzenden en betaling vastleggen zijn afzonderlijke gebeurtenissen.
5. Als daarna een kost binnenkomt, krijgt die de status ‘Nog te verwerken’. De originele factuur en de btw-onderbouwing blijven herleidbaar. Bij openen vanuit de btw-aangifte brengt Sluiten je weer bij dezelfde kwartaalregel.

### Welke gegevens horen bij elkaar?

| Gebeurtenis | Direct zichtbaar gevolg | Wat stabiel moet blijven |
|---|---|---|
| Project starten of wisselen | Menubalk, Vandaag, lopende status en Uren tonen hetzelfde blok | Een andere klant bekijken verandert geen timer. |
| Blok corrigeren | Dag, project, rapport en open concept worden opnieuw berekend | Eerder uitgegeven bedragen, urenstaat en bijlagen blijven herleidbaar. |
| Pauze of afronding wijzigen | Een rekenvoorbeeld toont bruto, netto en facturabel | De bestaande historie verandert alleen na een bewuste keuze. |
| Uitgave toevoegen | De juiste klant en periode tonen de nieuwe regel of een nagekomen post | Doorberekenbaar, gefactureerd en betaald blijven verschillende begrippen. |
| Factuur uitgeven | Historie en btw gebruiken het bewaarde document | Een uitgifte bewijst geen verzending of betaling. |
| Verzenden mislukt | De factuur blijft bestaan en biedt Opnieuw proberen | Opnieuw proberen maakt geen extra nummer of tweede document. |
| Btw-bedrag openen | De betrokken documenten zijn zichtbaar en aanklikbaar | Terug herstelt kwartaal, tarief en selectie. |

## Look-and-feel

**Waar je oog nu heen gaat.** Op Vandaag winnen het logo, de herhaalde klantnamen en de rij met startknoppen het van de voortgang van je dag. Bij Facturen domineert de grijze stapel met invoervelden. Het bedrag waarop je beslist is een klein deel van een lange zin. Bij Uren is de tabel juist prettig dicht, totdat je een regel opent. Ik zou die drie schermen elk een ander visueel zwaartepunt geven.

| Onderdeel | Wat ik zou veranderen | Waarom |
|---|---|---|
| Vandaag | Actief project bovenaan, timer in cijfers met vaste breedte, daaronder één smalle lijst met recent werk. Versienummer naar Info. | Je ziet in één oogopslag wat doorloopt en waar je kunt stoppen. |
| Werkbalk | Links titel en periode, rechts primaire actie. Toon klant en actieve filters samen op een tweede regel als de breedte dat vraagt. | De indeling blijft herkenbaar bij een geopend detailpaneel. |
| Urenlijst | Datum, begin–einde, klant/project, netto en bedrag krijgen voorrang. Bron, status en lange notities kunnen naar de geselecteerde regel. | Je kunt meer uren vergelijken zonder horizontaal te zoeken. |
| Detail | Bovenaan ‘Atlas · Ontwerp’ met dag en sluitknop. Daaronder tijd, pauze, netto, notitie en tags. Verwijderen op afstand van bewaren. | Een intern bloknummer zoals Block 4 helpt minder bij het herkennen van de juiste regel. |
| Klanten | Eén duidelijke selectie in de klantenlijst, een herkenbare klantkop en korte groepen met eigen bewerkactie. | De huidige twee zijbalken zijn bruikbaar als de tweede zichtbaar een lijst binnen Klanten is. |
| Facturen | Ritme van een macOS-lijst. Bedragen rechts uitgelijnd, verzend- en betaalstatus in woorden, gekozen regel met specificatie. | Grote of afwijkende bedragen springen eruit zonder extra kleuren. |
| Typografie | Gebruik de ingebouwde tekststijlen. Geef totalen en lopende tijd meer gewicht. Houd essentiële bedragen uit kleine grijze bijzinnen. | Verbetert het lezen van een lange lijst en ondersteunt grotere systeemtekst. |
| Kleur | Blauw voor geselecteerde onderdelen en bedienbare acties, groen met tekst voor een actieve of afgeronde toestand, oranje voor een concrete afwijking. | Een groen vinkje mag niet tegelijk ‘mag op de factuur’ en ‘staat op de factuur’ suggereren. |
| Lege toestand | Leg het verschil uit tussen geen werk, een leeg filter en een ontbrekend project. Bied één volgende handeling. | Dezelfde lege tabel krijgt afhankelijk van de oorzaak een andere oplossing. |
| Toetsenbord | Behoud ⌘O, ⌘I, ⌘, en de bestaande sneltoetsen voor bewerken. Laat Escape eerst de bovenste tijdelijke laag sluiten en de focus teruggeven. | Ervaren gebruikers kunnen doorwerken en hebben een voorspelbare weg terug. |

**Drie voorbeelden van tekst die helpt beslissen**

| Nu | Voorstel voor een Nederlandstalige interface |
|---|---|
| Stopped / Working | Geen timer actief · Start recent project / Atlas · Ontwerp · 0:45 |
| No active projects, met uitgeschakelde Start | Maak het eerste project voor Atlas |
| 0.00 h worked · no rate · subtotal … | Vaste vergoeding voor december · €250 excl. btw |

## Nieuwe functies die iets toevoegen

Ik zou deze uitbreidingen pas bouwen wanneer de onderliggende tijd, selectie en factuurstatus betrouwbaar zijn. Ze passen allemaal in de bestaande vier onderdelen.

1. **Dag afronden op Vandaag.** Toon alleen uitzonderingen die iets vragen, bijvoorbeeld twee overlappende timers, een open einde of een nog te beoordelen automatisch blok. Klikken opent de betreffende regel in Uren. Als alles klopt, volstaat een rustige samenvatting. Een lege plek tussen twee blokken is op zichzelf geen fout.
2. **‘Hoe komt dit bedrag tot stand?’ bij elk totaal.** Laat de berekening van registratie naar pauze, reistijd, afronding, tarief, vaste vergoeding, kosten en btw volgen. Iedere afwijkende regel brengt je bij de bron. Deze ene functie verbindt drie nu losse manieren van controleren.
3. **Nagekomen werk binnen Facturatie.** Toon per klant het verschil sinds uitgifte met de betrokken uren of kosten. Laat de gebruiker kiezen hoe hij die afhandelt en voorkom dat dezelfde post opnieuw wordt voorgesteld. Geen automatische credit of verzending.
4. **Budget op het moment van werken.** De app kent al projectbudgetten en waarschuwingen op 80% en 100%. Toon bij het gekozen project ‘Nog 2:15 van 20:00’ als dat relevant is, met een klik naar de onderliggende uren. Een losse budgetpagina kan achterwege blijven.
5. **‘Waarom loopt deze timer?’ bij de actieve registratie.** Laat zien of de oorzaak een handmatige start, netwerk of locatie was, met een eenvoudige correctie van project en starttijd. Toon dit alleen als het helpt. Laat exacte netwerkgegevens uit de normale werkweergave.
6. **Snelle invoer op de juiste plek.** Bied bij een gekozen dag of klant één plusmenu voor tijd, kosten of kilometers. Neem de zichtbare selectie over en toon die boven het formulier. De twee huidige ingangen voor een tijdblok kunnen zo dezelfde logica gebruiken.

**Wat ik voorlopig zou laten liggen.** Een apart dashboard, extra analysevensters, een tabblad per grafiek, meer permanent zichtbare statistieken en een volledige visuele restyling. Ze helpen weinig bij de testgevallen waarin je tijd, invoer of overzicht kwijtraakt.

## Volgorde van aanpak

| Ronde | Inhoud | Klaar wanneer |
|---|---|---|
| 1 · Betrouwbaarheid | K1–K3 en de risico's E2–E6, E8–E10. Eerst een test voor iedere fout en een controle op de twee vermoedens uit de code. | Eén nummer heeft één bedrag. Een concept overleeft navigatie. Filters blijven bereikbaar. Een wissel is voorspelbaar. Selectie en periode kloppen. |
| 2 · Eén venster | E1 en E7, de routes uit de venstertabel, de terugactie, een compact menu en het verwijderen van dubbele navigatie. | De acht routes werken herhaaldelijk in één venster. Een geopend detail past ook bij 1100 en 1180 punten. |
| 3 · Minder zoektijd | Eerste klant en project, compacte Vandaag-lijst, klantafspraken, factuurcontrole, tekst en contrast. | Een nieuwe gebruiker kan tijd registreren, corrigeren en verklaren zonder een scherm te moeten zoeken. |
| 4 · Extra waarde | Dag afronden, berekening openen, nagekomen werk, budget en herkenning in context. | Elke toevoeging helpt een bestaande taak afmaken en vereist geen nieuwe hoofdbestemming. |

**Eerste zichtbare verbetering voor jou.** Terwijl de financiële gevallen worden afgedekt, zou ik de menubalk, Vandaag en de sneltoetsen direct naar het bestaande hoofdvenster laten wijzen. Daarna kunnen de oude vensters verdwijnen, zodra alle details en terugroutes in het hoofdvenster werken. Zo merk je de verbetering al in de eerste uitgave.

### Vijf praktische acceptatietests

1. **Een gewone dag.** Start vanuit de menubalk, wissel tweemaal van klant, pauzeer en beëindig vanuit pauze. Eén zelfstandig venster, geen onbedoelde overlap en geen extra minuut om te kunnen stoppen.
2. **Een correctie tussendoor.** Open de werkweek, wijzig een notitie, ga via een klant naar een project en terug. Onderweg blijven invoer, oorspronkelijke regel en week bewaard. Herhaal met het toetsenbord.
3. **Een kleine laptop.** Zet tags en doelen aan, selecteer een lang project, open het bewerkingspaneel en wissel tussen tabel en tijdlijn. Alle primaire bediening blijft bereikbaar en de tekst blijft leesbaar.
4. **Einde van de maand.** Controleer een vaste vergoeding, reiskosten, een ontbrekend adres, een inkoopnummer en twee valuta. Repareer het adres ter plekke. Controleer het resultaat en wissel tweemaal tussen november en december.
5. **Na het versturen.** Open een eerder uitgegeven testdocument via Btw. Voeg in een proefomgeving een nagekomen kost en een uurcorrectie toe. Oorspronkelijk document, bijlagen en btw blijven verklaarbaar. De afwijking staat één keer in beeld en Terug herstelt het kwartaal.


## Onderbouwing en testgrenzen

Ik heb de geïnstalleerde macOS-app geopend en met CuaDriver 0.70.5 bediend. De uitvoerbare bestanden van de installatie en de lokale app-build hadden dezelfde SHA-256-controlesom. De twee extra sessies draaiden met aparte, tijdelijke databases. De eerste begon leeg met Studio Maan. De tweede bevatte vijf actieve en één gearchiveerde klant, verschillende periodes, een lange naam, projecten, een vaste vergoeding, tags, reis- en werktijd, pauzes, kosten, euro's en dollars. Opnamen kunnen verschillende momenten in die testreeks tonen.

De testgegevens zijn lokaal voorbereid. Ik heb een fictieve klant en een project via de interface aangemaakt, timers bediend en concepten getypt. De voorbeeldfactuur en de twee UBL-exports kwamen uit de lokale opdrachtregelversie met de testdatabase. Ik heb de uitkomst vergeleken met de geopende app, de XML-bedragen gelezen en de bestanden vergeleken. Ik heb hiervoor geen e-mail verstuurd, betaalstatus gewijzigd of echte uren of klantgegevens gebruikt. Beide testsessies zijn afgesloten. De eigen, al draaiende instantie is blijven draaien.

### Waar de oorzaak te vinden is

De verwijzingen slaan op de werkmap tijdens de test. Daar waren al lokale Swift-wijzigingen aanwezig. De bron is gebruikt als verklaring of om een risico te signaleren. De geopende app is leidend voor de waarnemingen.

| Onderwerp | Relevante plek in de bron |
|---|---|
| Vensters en ingangen | TickoalaApp.swift 29–89, WorkspaceWindow.swift 39–111 en 154–181, MenuContent.swift 118–141, MainWindow.swift 128–162, SettingsWindow.swift 215–246, AppDelegate.swift 391 |
| Standaard klantkeuze en archief | CustomersWindow.swift 14–25, 94–96 en 164–189. AppModel.swift 685, 781–786 en 1097 e.v. |
| Timers en snelstart | AppModel.swift 1200–1205 en 1624–1627, TickoalaCore/Tracker.swift 361–382 |
| Tabel, detail en datumvoorstel | OverviewWindow.swift 39–74, 109–180, 307–390, 488–646 en 655–675 |
| Tags, pauze, rapport en as | AppModel.swift 175, 1640–1754 en 2011–2019, ChartPane.swift 73–123 |
| Kosten en invoercontrole | ExpensesWindow.swift 93–109, 173–192 en 258–329 |
| Factuurkaart en concept | AppModel.swift 2093–2120, InvoicesWindow.swift 11–14, 304–387, 414–447, 473–510 en 550–558 |
| Vastgelegde uitgifte en periode | TickoalaCore/Invoicing.swift 414–455 en 1255–1261 |
| Document, urenstaat en CSV | AppModel.swift 2215–2255, 2290–2304 en 2349 e.v., InvoicesWindow.swift 715–724 |
| Btw en terugkeer | VATWindow.swift 58–89 en 145–160, WorkspaceWindow.swift 154–171 |
| Eerste gebruik en woordkeuze | WelcomeWindow.swift 152–165, CustomersWindow.swift 347, 412–456 en 699, SettingsWindow.swift 274–282 |

**Aanvullend aandachtspunt uit de code.** De CSV-knop op Vandaag gebruikt de periode, klant en tag van het urenoverzicht. Die keuze is op Vandaag niet volledig zichtbaar. Ik zou daar alleen ‘Exporteer vandaag’ aanbieden of de algemene export naar Uren verplaatsen met de selectie in de knop of dialoog. De export via deze knop is niet uitgevoerd.

### Welke schermen zijn geraakt?

De telling gaat over 33 benoemde schermen en varianten in vijf taakgebieden. Dezelfde functie kan apart zijn geteld als het gedrag van de losse en ingebouwde variant verschilt. Een extra klik, klant of vensterbreedte is geen apart scherm. De tientallen tussenstappen zijn geen extra bevindingen.

| Gebied | Met CuaDriver geopend | Alleen uit de bron bekeken |
|---|---|---|
| Werkdag · 4 van 5 | Welkom, klant en eerste project in het losse klantenvenster, Vandaag met starten en stoppen, menubalk | De automatische projectvraag bij aankomst vereiste een echt detectiemoment. |
| Uren · 7 van 7 | Ingebouwd overzicht, los overzicht, bewerkingspaneel, nieuw blok, tijdlijn, grafiek, heatmap | Geen extra variant in de inventaris. |
| Klanten · 5 van 5 | Ingebouwde lijst, nieuwe klant, los klantdetail, projectbeheer, nieuw project | Geen extra variant in de inventaris. |
| Facturatie · 8 van 8 | Ingebouwde en losse Kosten, invoer uitgave of kilometers, ingebouwde en losse Facturen, document uit de historie, ingebouwde en losse Btw | Geen extra variant in de inventaris. |
| Instellingen · 5 van 8 | Algemeen, Beheer, Detectie, Werkdag, Updates | Geen gewone ingang gevonden naar los Werkdag. Beide varianten van factuurinstellingen overgeslagen wegens de gedeelde macOS-sleutelhanger. |

### Wat de controles wel en niet zeggen

- **Beelden en bediening.** Schermbeelden, vensterlijsten, toegankelijkheidstekst en gerichte herhaling van de belangrijkste routes zijn de basis. De bewijsbeelden zijn uitsneden of combinaties van echte testopnamen. Omlijningen en tussenkopjes zijn in het verslag toegevoegd. Er is geen voorspelling van het aantal uren tijdwinst en geen totaalscore.
- **Better Design.** Ik gebruikte de richtlijnen voor SwiftUI, visuele hiërarchie, navigatie, formulieren, tabellen en schermtoestanden. Voor de tekstcontrole heb ik de macOS-werkruimte als context gebruikt. De telefoonspecifieke beoordeling is voor geen enkel scherm uitgevoerd. Technische afkortingen en testnamen zijn handmatig beoordeeld. De automatische structuurcontrole voor webpagina’s kon de SwiftUI-bron niet beoordelen. Ik heb daarom de echte vensterbeelden en code naast elkaar gelegd.
- **Maatvoering.** Voor de live hoofdonderdelen en meerdere formulieren zijn posities uit de macOS-toegankelijkheidsstructuur gecontroleerd. Voor Welkom en het uitgeklapte menubalkmenu was geen bruikbare afzonderlijke meting van de elementen beschikbaar. De vier ongeopende varianten hebben geen live tekst- of positiemeting. Formulieren en varianten delen soms dezelfde meetopname. De automatische controle signaleerde herhaaldelijk overloop in de losse kostentabel, maar miste de visueel aantoonbare botsing in Uren. De gekozen hoofdvenstermaten waren 1100, 1180 en 1440 punten breed. Geen 1728-test of telefoonformaten. Het hoofdvenster heeft een minimum van 1100 punten.
- **Toegankelijkheid.** Enkele toetsenbordacties, waaronder Tab en Escape, zijn gebruikt. Volledige bediening zonder muis, VoiceOver, aangepaste tekstgrootte, bewegingsvoorkeuren, donkere modus, alle focusvolgordes en contrast van iedere knop zijn niet geverifieerd. De contraststeekproef geldt voor de aangegeven tekstelementen in één lichte weergave.
- **Buiten de praktijktest.** Geen echte wifi- of locatieovergang, slaap/hervatten, langdurige inactiviteit, weekmail, automatische update, import, back-upherstel, destructieve verwijdering, definitieve credit, betaling, echte verzending of volledige PDF-controle. Geen slepen van tijdlijnblokken of volledige test van waarschuwingsgrenzen. Deze acties zouden extra systeemtoestanden, externe gevolgen of een aparte testopzet vragen. De nieuwe indeling en acceptatietests zijn aanbevelingen. De app is niet aangepast.

