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
- S9 App, online and offline: pending the user's approval of the mobile page.

## Tasks
- [ ] T1 Web: S1-S8. Route: delegated (user asked for a subagent).
- [ ] T2 App page with before and after of every online and offline screen. Route: inline.
- [ ] T3 App: S9. Blocked on T2 approval.

## Log
- L1 (user, 2026-12-22): "cuando termines todo vamos a pasar a tema diseno que crees que se puede mejorar ya que es un juego para jovenes tanto el diseno mobile como el de la web"
- L2 (user, 2026-12-22): "si lo que me sugieres para la web me parece mucho mejor pero si la web la abren en una laptop como seria el diseno? y para mobile que me sugieres"
- L3 (user, 2026-12-22): "dame el mobile solo con la comparativa de antes y despues y que sea de todo lo que sugieres todas las interfaces"
- L4 (user, 2026-12-22): "el web lo veo bien puedes mandar un sub agente haciendolo mientras o como estimes, recuerda en la app tienes que ensenarme el diseno de lo online y lo offline tambien recuerda que tiene para las dos cosas"
