# 1BP461 Case Studies in Capital Markets and Banking

> Zdroje: materiály vyučujícího nahrané do InSIS (`1BP453_00…05_*.pdf`, `Lecture_*.R`, `1BP461_Homework_01_2026.pdf`) a `sylabus.txt`. Poznámky jsou **česky** s anglickými pojmy v závorce, otázky do quizu **anglicky** (výuka i test jsou anglicky).

## ⚠️ Sylabus ≠ skutečná výuka

Sylabus v InSIS slibuje teorii derivátů a řízení rizika podle Witzanyho (swapy, CDS, exotické opce, VaR/ES). **Skutečný předmět je kvantitativní správa portfolia v R.** Slidy mají v záhlaví „Quantitative Portfolio Management“ a soubory se jmenují `1BP453_*`, takže je vyučující převzal z jiného kurzu. Řídíme se tím, co se skutečně učilo (slidy 00–05 a skripty L01–L04), ne sylabem. Z osnovy v úvodní prezentaci (`1BP453_00`, s. 4) se probraly jen bloky R a akciové trhy, doplněné o řízení rizika (slidy 05). Dluhopisy, FX, futures a opce se neučily. Podklady jsou podle studenta kompletní (12. 12. 2026). Dřívější verze poznámek ze sylabu je v gitu (commit `d44e18b` a starší).

## Přehled

| | |
|---|---|
| Kredity | 4 ECTS, jen přednášky (Út 14:30–16:00 NB B) |
| Vyučující | Ing. Milan Fičura, Ph.D. (milan.ficura@vse.cz) |
| Jazyk | angličtina |
| Nástroj | R + RStudio (balíčky tidyverse, tidyquant, MASS, pracma) |
| Ukončení | semestrální projekty (50 %) + závěrečný test (50 %) |

## Hodnocení

| Část | Váha |
|---|---|
| Course projects (semestrální projekty) | **50 %** |
| Final test (závěrečný test) | **50 %** |

Známky: 1 = 90–100 % · 2 = 75–89 % · 3 = 60–74 % · 4+ = 50–59 % (možná oprava) · 4 = 0–49 % (bez opravy). Slajd píše „projects“ v množném čísle, takže úkolů bude nejspíš víc než jeden.

## Osnova z úvodní prezentace (`1BP453_00`, s. 4)

Osnova slibovala bloky Introduction to R, Stock markets, Bond markets, FX markets, Futures markets a Option markets. Probraly se jen první dva (a řízení rizika navíc), viz tabulka níže.

## Odpřednášené podklady

| Datum v InSIS | Podklad | Téma v poznámkách |
|---|---|---|
| 24. 9. | `1BP453_00_Course_Introduction`, `1BP453_01_Introduction_to_R` | 1 |
| 6. 10. | `Lecture_01_Script_01–06` (Basics, Vectors, Cycles, Functions, Matrices, Lists) | 1 |
| 13. 10. | `1BP453_02_R_Packages` | 2 |
| 14. 10. | `Lecture_02_Script_01–03` (Tidyverse, Tidyquant, Case Study SP500 Crashes) | 1, 2 |
| 20. 10. | `1BP453_03_Portfolio_Optimization` | 3 |
| 27. 10. | `1BP453_04_Factor_Models` | 4 |
| 10. 11. | `Lecture_03_Script_01–02` (Portfolio Optimization ETF, + Constrained) a **zadání Homework 1** | 3 |
| 12. 12. | `Lecture_03_Script_04_CAPM`, `Lecture_04_Script_01–02` (Fama-French factors, model) | 3, 4 |
| 12. 12. | `1BP453_05_Portfolio_Risk_Management` (VaR, ES, GARCH) | 5 |
| 16. 12. | `Lecture_05_Script_01–03` (Value at Risk, GARCH Model, DCC GARCH), pokyny k testu, datasety a `Install_R_packages.R` (`test/`) | 5, test |

Data jsou data nahrání podkladů do repozitáře, ne nutně dny přednášek. Týden tématu 5 (12) je odhad.

## Témata

| # | Téma | Podklady | Klíčové pojmy |
|---|---|---|---|
| 1 | R pro čtení skriptů | slidy 01, L01, L02_S01 | pipe, `group_by`/`summarize`, `lag`, dlouhý × široký formát, matice a `%*%`, `lm` |
| 2 | Data, výnosy a S&P 500 | slidy 02, L02_S02–03 | `tq_get`, upravené ceny, log × prosté výnosy, kumulativní výnos, drawdown, t-test, robustnost, Monday effect |
| 3 | Optimalizace portfolia a CAPM | slidy 03, L03_S01–02, L03_S04 | diverzifikace, MPT, efficient frontier, CML, minimum variance, tangency, Sharpe, omezení vah (`fmincon`), in/out-of-sample, CAPM, SML, beta, low-beta anomálie, BaB |
| 4 | Faktorové modely | slidy 04, L04_S01–02 | SMB, HML, RMW, CMA, Mom, reversal, rebalancing, faktorový model $\mu$ a $\Sigma$, alfa × prémie, Fama-MacBeth |
| 5 | Řízení rizika | slidy 05, L05_S01–03, L04_S02 ř. 433–480 | VaR, CVaR (expected shortfall), škálování $\sqrt h$, tlusté chvosty, volatility clustering, GARCH(1,1), DCC-GARCH, dynamický VaR |

Postup v R ke každému tématu: `courses/case-studies-kucharka.html`.

## Úkol 1 (Homework 1)

| | |
|---|---|
| Deadline | **15. 12. 2026** |
| Kam | odevzdávárna v InSIS |
| Jazyk | R |
| Co odevzdat | **(A)** krátký report (Word/PDF): kroky analýzy, výsledky, diskuse a interpretace · **(B)** R kód. Obojí je povinné. |
| Část 1 | mean-variance optimalizace 8 ETF (SPY, EFA, LQD, HYG, VNQ, REM, GLD, TLT): portfolia A equal-weight, B minimum-variance, C tangency, D constrained tangency (0 < w < 0,5); in-sample 2007/05–2023/12, out-sample 2024/01–2026/10, rf = 3 % p.a. |
| Část 2 | čtyři dual-momentum strategie (Equity SPY/EFA, Credit LQD/HYG, Real estate VNQ/REM, Stress GLD/TLT, vždy proti BIL), pak stejná optimalizace A–D na výnosech strategií |

Návod krok za krokem je v poznámkách (`courses/case-studies.html#ukol-1`).

## Literatura (slajd 3 úvodní prezentace)

- **Základní (RQ):** WITZANY, J. *Financial Derivatives. Valuation, Hedging and Risk Management.* 2013
- Doporučená (RE): WITZANY, J. *International Financial Markets.* 2012 · HULL, J. *Options, Futures and Other Derivatives.* 2015 · HULL, J. *Risk Management and Financial Institutions.* 2012 · BODIE, KANE, MARCUS. *Investments.* 2009 · EAKINS, MISHKIN. *Financial Markets and Institutions.* 2018 · WILMOTT, P. *Paul Wilmott on Quantitative Finance, Vol. 2.* 2006 · RAČEV, S. *Financial Econometrics.* 2007
- K úkolu 2: ANTONACCI, G. (2017) *Risk Premia Harvesting Through Dual Momentum* (odkaz v zadání, v podkladech není)

## Na co se zaměřit

- **Závěrečný test (50 %, v harmonogramu 18. 12. 2026, 16:15, SB 107):** 3 h v RStudiu na školním PC bez internetu, 4 případové studie. Data jsou v xlsx (`test/`, pokyny v `test/1BP461_-_Final_test_instructions_for_students.docx`): Part 1 = 30 akcií DJIA 2019–2026, Part 2 = 7 ETF 2005–2026, Part 3 = FF portfolia podle reziduálního rozptylu + FF5 + Mom 1963–2026, Part 4 = SPY 1995–2026. Před testem je ~15 min s internetem na stažení materiálů a `Install_R_packages.R`. Odevzdává se R kód a docx s odpověďmi na flashku dozoru (složka `PRIJMENI_JMENO`).
- **Šablony:** `test/Sablona_Part1_DJIA.R`, `Sablona_Part2_ETF.R`, `Sablona_Part3_FF.R`, `Sablona_Part4_SPY.R` (načtou xlsx a projdou typické úlohy, ověřeno přes `Rscript`), postup v kuchařce, sekce T.
- **Co trénovat:** upravit skript (tickery, období, `sYear`, $r_f$, meze vah), spustit ho a výsledek interpretovat (Sharpe p.a., váhy, beta, p-hodnota, VaR)
- **Početní minimum:** Sharpe a jeho anualizace $\sqrt{12}$, CAPM očekávaný výnos, VaR $= \sigma_w q_\alpha$ a škálování $\sqrt h$

## Otevřené otázky

- Je povoleno kopírovat do pracovní složky vlastní soubory z flashky (šablony, kuchařka)? Pokyny to nezmiňují.
- Formát a internet jsou vyřešené pokyny ze 17. 12. (RStudio, bez internetu, data v xlsx, balíčky přes `Install_R_packages.R`).
- Kolik bude „course projects“ a jak se dělí 50 %?
