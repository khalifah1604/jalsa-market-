# Taste

- Rejects partial fixes that leave unrecoverable edge cases (e.g. users losing access permanently if browser data is cleared); expects solutions to be complete and safe by design, with a recovery path for every case. Confidence: 0.65
- Expects claims that a flow "works" to be backed by reading/tracing the actual code path and exercising it — unverified or assumed-working statements are called out as hallucination. Confidence: 0.65
- Wants the implemented fix plus the minimal steps to apply it ("just give me solution"), not long explanations, option menus, or being asked to choose an approach — reaching conclusions/asking which option to build is read as not answering. Confidence: 0.7
