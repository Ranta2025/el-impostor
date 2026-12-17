# impostor-app — El Impostor mobile core

Flutter Android app for the party word game "El Impostor" (one phone, pass-and-play, offline, free) implementing the chosen final design (Aurora de cartas + Los Sospechosos) with selectable themes.
Status: T1–T7 done (50 tests, analyze clean); T8 pending.

## Specs

- **S1 — Concept.** "el juego es el que le sale una palabra a todos menos al impostor que le pueden dar una pista o no dependiendo si se escoge"; "la voy a hacer mas amplia con mas categorias y mas completa". Everyone sees the same secret word except the impostor, who may receive a related hint.
- **S2 — Session.** "ahora nosotros lo jugamos con un unico telefono eso es lo que planteas no ?". v1 is one device, pass-and-play, fully offline during play, no accounts and no paywall; the home footnote reads "Sin internet · Sin cuentas · Sin pagos".
- **S3 — Visual direction.** "ese ultimo diseno esta bien nos quedamos con ese" — implement `design/impostor-app/06-aurora-cartas.html` and `design/impostor-app/07-personajes.html`; "moderno juvenil que es un juego que sea comoda intruitiva y llame la atencion"; "recuerda siempre juvenil que llame la atencion que digan que lindo".
- **S4 — Themes.** "ahora puede tener varios theme, y el la paleta de color de los anteriores disenos". Eight built-in themes: Aurora, Chicle, Lima, Sunset, Noche (from artboard 06) plus the palettes of directions A Medianoche, B Confeti and C Mazo. Selection persists locally and every theme passes a WCAG AA contrast test for its text/button/card pairs.
- **S5 — Characters.** "crea mazcotas propias que puedas usarse como entiendas que quede mejor a la larga" → "Los Sospechosos": six characters (Bolo, Cubi, Gota, Tubi, Fanti, Michi) with five expressions each — normal ("Lista de jugadores"), closed ("Pasá el teléfono"), suspicion ("Votación"), impostor ("Tu carta · resultado"), happy ("Ganadores · podio"). Each player picks a character; one large character per screen max.
- **S6 — Core loop screens** (copy and states from artboard 06):
  - Inicio: "¿Quién está mintiendo?", "JUGADORES", "PARTIDA" with MODO ("Clásico", "Incógnito", "Caos"), CATEGORÍAS ("3 mezcladas"), IMPOSTORES stepper, "PISTA AL IMPOSTOR", "Repartir cartas".
  - Categorías: search, category grid with word counts, "Al azar", "Listo", stacked-selection summary "3 mazos / 191 palabras · sin repetir".
  - Pasá el teléfono: "ESTA CARTA ES PARA", "Mantené para dar vuelta", "Los demás, ¡ojos afuera! Al soltar, vuelve boca abajo." Hold-to-reveal is mandatory: the role is visible only while pressed.
  - Revelado tripulante: category tag, big word, "Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!".
  - Revelado impostor: "Sos el IMPOSTOR", "TU PISTA", hint word (related, never the secret word); in Incógnito the impostor receives a fake word and no "IMPOSTOR" label.
  - Ronda de pistas: "AHORA HABLA", "Una palabra o una frase corta", 30 s clock, speaking order with "HABLANDO", "Siguiente: <name>".
  - Votación: "¿Quién es el impostor?", "Decidan en voz alta y marquen al más votado.", character cards with suspicion faces, selected card lifted with "ELEGIDO", "Revelar a <name>".
  - Resultado: "¡LO ATRAPARON!" / escape guess "ÚLTIMA CHANCE" with "Sí, acertó" / "No acertó", "LA PALABRA ERA", podium, "Marcador" and "Otra ronda". If a citizen is accused the impostors win and the real impostor is revealed.
- **S7 — Rules and rounds.** 3–20 players; default 5 rounds per game; impostor count 1–3, clamped so at least half the table remains citizens; Caos picks the impostor count at random each round; a round is word → secret deal → speaking order → clues → vote → result → score. Citizens win the round when the accused is an impostor and the escape guess fails; otherwise impostors win. Each winner gets +1. No repeated words across rounds while the pool allows; speaking order is shuffled each round.
- **S8 — Content.** Curated bundled catalog with categories including "Comida", "Cine y series", "Fútbol", "Lugares", "Animales", "Videojuegos", "Famosos" and "Previa del finde". Every word carries a related hint (never the word itself) and a difficulty level (1–3). A validator test enforces unique ids, unique words, non-empty hints, hint ≠ word, hint not containing the word, and minimum words per category.
- **S9 — Local state.** Chosen theme, animations preference ("Animaciones"), recent used words and the current 5-round session live on the device only; theme, animations and recent-word memory survive an app restart. All interactive states show feedback; controls meet ~44 px touch targets and focus/contrast rules.

## Tasks

- T1 | S1,S2 | inline | scaffold Flutter Android project, analysis and test setup | c6bc49d ✅
- T2 | S4 | inline | theme tokens, eight palettes and contrast tests | f4e1235 ✅
- T3 | S5 | inline | Los Sospechosos character painters and expressions | 130cf52 ✅
- T4 | S8 | inline | content catalog, validator and lookup | f798ec9 ✅
- T5 | S7,S9 | inline | rules engine, round state machine, recent-word memory and persistence | 829f638 ✅
- T6 | S3,S4,S9 | worker mxrvsg9b-1-eoq0 | home, categories and theme settings screens | 9f4fae8 ✅
- T7 | S3,S6 | worker mxrvsg9b-1-eoq0 | handoff, hold-to-reveal, clue round, vote and result screens | fb1cb21 ✅
- T8 | S3,S6,S9 | inline | Android release build + emulator run (widget tests already in T6/T7) | debug APK runs on emulator and phone; release build pending
- T9 | S3,S4,S6,S9 | inline | design polish from the emulator audit (L7): fill dead space, home fan, handoff card, vote grid, result podium with ties, last chance, theme previews, category tiles, free character default, bigger speaker | pending

## Log

- L1 (user): "mira lo que vamos a hacer, estaba jugando hoy con mis amigos el famoso juego del impostor en el telefono de una amiga, y tenia pocas categorias y para desbloquear habia que pagar, el juego es el que le sale una palabra a todos menos al impostor que le pueden dar una pista o no dependiendo si se escoge y asi sabes a cual me refiero y dije tranquilo como buenos informaticos la voy a hacer mas amplia con mas categorias y mas completa, sabes la aplicaicon que digo , sino busca referencias de ella , pense que con un flutter bastastaba que crees y crea un plan con todo lo que va a tener para que sea lo mas completa posible, piensa en todas las posibilidades y en todo lo que puede tener para divertirnos mas"
- L2 (user): "ese ultimo diseno esta bien nos quedamos con ese , ahora puede tener varios theme, y el la paleta de color de los anteriores disenos, ya puedes empezar a implementar" — design decision: `design/impostor-app/06-aurora-cartas.html` + `design/impostor-app/07-personajes.html`; the other artboards are alternatives. User also required "recuerda siempre juvenil que llame la atencion que digan que lindo".
- L3 (user, earlier scope): "ahora nosotros lo jugamos con un unico telefono eso es lo que planteas no ?"; releases on GitHub with in-app updates remain a later feature (separate pipeline feature; needs repo coordinates).
- L4 (decision): v1 starter catalog is a curated bundled subset (16 categories) so the loop is playable now; expanding the catalog toward the 30+/1.500+ plan target stays open as follow-up content work, as do custom categories and the GitHub release/updater feature.
- L5 (evidence): worker finished T6/T7; parent re-ran `flutter analyze` (No issues) and `flutter test` (50 passed). Omitted artboard-only extras: accent picker, sound switch, update banner, create-category tile, civilian tip box, per-voter tally. RDD assess: medium, review not due.
- L6 (user): "cuando el sub agente termine cierra completo todo gentle shell y que habra de cero asi se debe solucionar todo" — restart requested after the gentle-pi 5.4.0 update broke the running session (stale chunk import).
- L7 (user): "prueba de nuevo haz una auditoria completa tu con el emulador pero ya vi cosas a mejorar que se peuden hacer mas bien en temas de diseno"; audit table shown; user chose "Todas las de la tabla". Findings: dead vertical space on every screen; small straight player row and duplicated "Sumá al menos 3 jugadores"; tiny tile emoji; handoff card small and layout jumps when "Listo" appears, no exit/round header; vote = 3 small cards in a row; result podium small, crowns one player on ties, shows 0-point player; last-chance panel small, "No acertó" low contrast on light theme; theme swatches muddy; category tiles low contrast and tiny emoji; add-player sheet always proposes Bolo; speaker avatar could be larger. Emulator crash cause: Impeller/Vulkan (fixed for debug in 1edb526).
