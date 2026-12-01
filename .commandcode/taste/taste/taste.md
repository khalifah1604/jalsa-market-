# Taste
- Rejects partial fixes that leave unrecoverable edge cases (e.g. users losing access permanently if browser data is cleared); expects solutions to be complete and safe by design, with a recovery path for every case. Confidence: 0.65
- Expects claims that a flow "works" to be backed by reading/tracing the actual code path and exercising it — unverified or assumed-working statements are called out as hallucination. Confidence: 0.65
- Wants the implemented fix plus the minimal steps to apply it ("just give me solution"), not long explanations, option menus, or being asked to choose an approach — reaching conclusions/asking which option to build is read as not answering. Confidence: 0.7
- Prefers direct DB edits via SQL queries in the SQL Editor over standalone Node scripts (e.g. "run a query for the edit instead of the reset.mjs"). Confidence: 0.7
- Maintains a `recovery.md` runbook and wants recovery/incident procedures documented there rather than only worked out in chat. Confidence: 0.6
- Prefers show/hide (eye) toggles on password inputs, applied consistently to every password field rather than only the login form. Confidence: 0.7
