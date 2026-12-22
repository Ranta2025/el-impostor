# Design refresh for a young audience
Objective: bring Los Sospechosos and stronger moments to every online screen, keep the main action always reachable. Branch feat/app-core, delivery ask-on-risk, no push.
Tests: web `npm run typecheck && npm test` in web/; app `flutter analyze && flutter test`. Approved mock-ups: https://claude.ai/artifact/Gq7dBCoPrQEmaK5qVKdRYg

## Specs
- S1 Characters. Every online player is one of the six suspects (bolo, cubi, gota, tubi, fanti, michi; recipe in lib/characters/suspects.dart), drawn as inline vector code, never image files. The suspect is `(n - 1) % 6` of the numeric player id `p<n>`, so web, app and every phone agree without a protocol change. Unknown id format falls back to the roster index. Expressions: normal by default, suspicion while voting, closed on the card back, impostor (mask) when revealed as impostor, happy for winners, the lobby and an innocent.
- S2 Reveal. Full-screen moment: about 1.2 s with the silhouette and the name, then the whole screen turns to the danger colour ("¡Era el impostor!") or the accent ("¡Era inocente!"), the character jumps, and the phone vibrates where supported. Other roles keep their current copy. With reduced motion or animations off, the final state shows at once without vibration. "Continuar" always reachable; a tie keeps its explanation.
- S3 Reach. Voice and chat are header icons with accessible names, unread count and mute state; voice controls and the mobile-data notice open from the icon. The main action of each phase stays visible without scrolling at 360x640, 390x844 and 1366x768; long content scrolls behind it. Nothing floats over content.
- S4 Lobby. Code, invite, players, a settings summary and "Empezar" fit one screen; full settings open on demand for the host; guests see the summary only. All current settings, limits and disabled reasons are kept.
- S5 Share. The final screen can share an image drawn on the device (winner with their character, last word, who lied, importor.vercel.app) through the system share sheet, with download as fallback. Nothing is uploaded.
- S6 Laptop, from 1000 px: three zones filling the viewport height: players left (character, voted or ready state, voice), game in the centre with the main action, clues and chat always open on the right. Number keys pick a vote, Enter confirms, the space bar holds the card. Shortcuts never fire while typing. The reveal covers the window.
- S7 Copy. Last round button "Ver el podio" instead of "Siguiente ronda"; online cards say "Tu carta", not "Esta carta es para"; online vote drops "Decidan en voz alta…"; mode names never break inside a word.
- S8 Keep. All eight themes readable, existing roles and secrecy (no screen may hint a hidden role before the reveal), all modes, keyboard and screen-reader access, no new runtime dependencies, bundle growth under 15 KB gzip.
- S9 App mock-ups: https://claude.ai/artifact/VpbjpYeJMuzpDz2MhGJjZq (approved, home changed by L5). S1-S5, S7 and S8 apply to the app too; no new dependencies and no image assets.
- S10 App home. Opens straight on the in-person setup with the saved players, so another game is one tap on "Repartir cartas". A full-width violet "Jugar online" button sits under the header. Players first, then a summary (Modo, Categorías, Impostores, Roles extra) whose rows open their controls; every current setting, limit and disabled reason is kept.
- S11 App in person. Help shows three illustrated steps for the chosen mode, the other modes one tap away. Reveal as S2, then "Última chance" and the rest of the round as today. Round result shows every player's points on the same screen, with no "Marcador" detour. Podium stands out the winner, handles ties, and shares as S5. Dibujo canvas uses the free height with undo as a header icon. Camaleón shows its 16 words at a readable size. Infiltrado centres the clock with the Maestro. No label is cut at 360x640, nor with large system text.
- S12 App online. Same characters by player id as S1; the violet card lifted with the finger, as in person; voice and chat as header icons with voice controls and the data notice inside; main action pinned at the bottom; lobby in one screen with settings on demand; "Invitar" opens the system share sheet.
- S13 Screens kept as they are: new player, categories, themes, settings, handoff, peek, clues, vote, questions and Maestro in person.
- S14 Icon: the masked suspect behind a card (lib/ui/app_mark.dart), also used in the app header.

## Tasks
- [x] T1 Web: S1-S8. Route: delegated (user asked for a subagent; independent of the app). Done: 171 tests, +6.9 KB gzip, five modes played to the end in Chromium.
- [x] T2 App page with before and after of every online and offline screen. Route: inline.
- [x] T5 Icon: S14, launcher layers, themed layer, splash and web icons. Route: inline.
- [x] T3 App in person: S10, S11, S13, header of S14, plus the shared reveal and share pieces. Route: delegated (parallel with T1, disjoint surfaces). Done: 418 app tests, analyzer clean, Kotlin compiles; share sheet and vibration not tried on a device.
- [x] T4 App online: S12, reusing T3's pieces. After T3. Done: 432 app tests, analyzer clean.

## Log
- L1 (user, 2026-12-22): "cuando termines todo vamos a pasar a tema diseno que crees que se puede mejorar ya que es un juego para jovenes tanto el diseno mobile como el de la web"
- L2 (user, 2026-12-22): "si lo que me sugieres para la web me parece mucho mejor pero si la web la abren en una laptop como seria el diseno? y para mobile que me sugieres"
- L3 (user, 2026-12-22): "dame el mobile solo con la comparativa de antes y despues y que sea de todo lo que sugieres todas las interfaces"
- L4 (user, 2026-12-22): "el web lo veo bien puedes mandar un sub agente haciendolo mientras o como estimes, recuerda en la app tienes que ensenarme el diseno de lo online y lo offline tambien recuerda que tiene para las dos cosas"
- L5 (user, 2026-12-22), on the app page: "me gusta pero en la principal no crees que es mejor que entre directo al presencial y que tenga un boton para oasar al omline". Verified: players and mode are already saved between games, so the direct home makes a repeat game one tap. Adopted; the two doors and "Repetir partida" are dropped.
- L6 (user, 2026-12-22): "hazta el icono de la app mejoralo". The old one drew the character at about a fifth of the width on near-black.
- L7 (2026-12-22) Web first pass reviewed against the mock-ups: 11 points sent back (connection dots over faces, lifting card, characters in last chance and result, clue beside its player, compact vote, podium steps, full-width bottom bar, new logo). In-person app reviewed and accepted; the logo in the share image got an outline because its card merged with the background.
- L8 (2026-12-22) Web second pass and online app reviewed on screen. Corrected in review: the online card hint was clipped at 360 px, a voice problem no longer opens a panel over the vote, and words in the Camaleón grid shrink instead of splitting. Next: independent verification, release preparation, then deploy with the user's go-ahead.
