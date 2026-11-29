# Aidacare Category Management

Direction (Paula, 29 Nov 2026): this started as a pricing board and is now the category management platform, the "bible" for every product. The team analyses each product here. Each product page holds everything about it, in sections: Price and position, Overview, Competitors, Why people buy (with Where we win / Where they win), Review, Internal (team only), History. Planned next, in this order: SWOT for each category and for each product (Paula and Luke review; once reviewed it is visible to everyone), then Actions and projects kept in the platform (not Wrike) and created from decisions and the SWOT, then Documents (ARTG, warranty, manuals, spec sheets). Internal data waits for the Cadence and GP reports.

Repo ptomazetti/aidacarecategorymanagemnt. Front end on GitHub Pages, database in Supabase.

Users: the category team (Paula, Josh, Anthony, Luke, David). There is no sales view.

Access (David Owen's step 2, Paula 27 Nov 2026): one site, two levels on the same pages. Public view, no login: products, specs, our LIST, and every section switched "Visible to sales" in the sections table (why people buy, competitor names, products and prices, and flyers start switched on). Team view, signed in with an email in members: everything, including cost, landed cost, margin, A/B/C/D/P1 prices, average sell price and sales, which are always team only and never switchable. Only Paula switches sections, in Main competitors and settings (Paula, 27 Nov 2026); new sections start as team only. Every product can have as many competitor products as the team wants (Paula, 27 Nov 2026). Step 3 competitor review: each competitor line is checked for business, product and website; a Disagree becomes a suggestion, and nothing changes the live data until Paula approves it on the Summary page or the product. Stage 1 is the category manager who owns the category (members.manager_id), stage 2 is David or Luke (members.final_reviewer); a product is confirmed when both agree. Each category has a competitor list (business, website, states where strong) that the weekly price search uses. Only Paula (role admin) changes prices and approves suggestions. Step 6: competitor_price_history keeps every weekly check by state (product price, freight, delivered price) and is never updated or deleted; the latest check is the current price, the product shows the national average delivered price, and a Detail page shows the state breakdown. price_changes records Price, Freight, Specs, Features, Range and New product changes, shown as Changed or New flags for 8 days. The weekly search rules are in docs/weekly-price-search.md. Steps 4 and 5 (team only, never switchable): data_uploads logs every upload with its dates; sales_by_sku (Cadence revenue and margin), gp_item_prices (cost, landed cost, GP list), gp_price_levels (A, B, C, D, P1) and average_sell_prices (retail only). The newest upload of each data set is used. SKUs roll up to products through product_codes and product_sizes item codes (ranges like "MWS449889 to MWS449894" are expanded). The Coverage page (#coverage) shows confirmed and open products, revenue and margin covered against a 70% target, the top 25% by revenue to review first, and SKUs selling but not on the board (never added automatically). Each product shows "Our internal prices" to the team. How to load the reports: docs/data-uploads.md. Only the five team emails in members can create or hold a login (checked in the database on sign-up and on email change). Sign-up is closed for every team email until Paula opens it for that person in Main competitors and settings, Team logins (30 minutes, one use; members.signup_open_until, functions open_signup and team_logins). Paula, 29 Nov 2026. Menu (Paula, 27 Nov 2026): Home, Categories (one button that lists each category manager and their categories), Summary, Report, Discontinued, then "Category team login". The customer state filter and the States page were removed; state prices are on each product's Detail page. Follow David Owen's steps document in order.

Follow these rules in every session.

## Design

- Do not change the layout, colours or menus unless Paula asks. Add new things inside the current design.
- Design refresh (Paula, 27 to 29 Nov 2026, direction A "Aidacare white"): computer has a left side menu, phone and tablet have a fixed header with page title, back arrow and a search magnifier, plus a bottom tab bar (Home, Categories, Summary, Report, Discontinued). Colours only from the Aidacare Brand Guide 2025, all as CSS variables on :root; no hard-coded hex in components. Price position: Below Teal, In line Lime, Above Coal, always with an arrow and a word. Montserrat for titles, product names and prices with tabular numbers. Prices on screen in whole dollars; exports keep cents. Report follows the QBR layout. Exports are branded .xlsx (Montserrat title, teal tag, Aptos body, Aspire logo, confidential footer). Site and export logo: the Aidacare logo supplied by Paula on 29 Nov 2026, img/aidacare-logo.png (keep proportions, at least 100 px wide). The approved Aspire logo stays in img/aspire-logo-primary.png for Aspire product material. Text must pass WCAG AA (checked with axe).
- The main view shows current products only. Discontinued products go on the Discontinued tab.
- Organise by category manager, then category, then product.

## Data and security

- The GitHub Pages site is public. Never put cost, landed cost, margin, A/B/C/D/P1 prices, average sell price or sales data in repo files. That data lives only in Supabase, behind login, protected by Row Level Security.
- Keep the data structure plain so it can move later to Microsoft (SharePoint, OneDrive, SQL Server): simple tables, clear column names, standard SQL. Every table must export to CSV.
- Compare prices GST-free, as they are. No GST added.

## Writing

- Australian English.
- No em dashes anywhere in site text.

## Where things are

- index.html: the whole site. Edit it directly. It holds no product data. It carries a noindex, nofollow robots tag. Edit buttons show only to Paula when signed in. Team-only sections carry a "Team only" tag for signed-in team members.
- Why people buy: tables why_people_buy, why_people_buy_comparison, open_checks and why_people_buy_progress, shown on each product page. Progress shows which products are Not started, Done or Skipped.
- SWOT (Paula, 29 Nov 2026): tables swot_entries (scope product or category, item_id, status draft, review or reviewed, updated and reviewed by name) and swot_points (box S, W, O or T, line 1 to 3, point, source: Sales data, Customer or showroom feedback, Competitor check, Our view). Each product page has a SWOT section, full width, with Fill in and See SWOT; it saves as you type. Team edits only while Draft; Send for review needs all 5 checks (a point in each box, a source for every point); only reviewers (members.swot_reviewer: Paula and Luke, change it there) mark Reviewed or reopen. All of this is enforced in save_swot_point and set_swot_status. Visitors see a SWOT only once it is Reviewed and the "swot" section is switched on (starts off). Category SWOT (built 29 Nov 2026): SWOT tab on each category page, same tables with scope category, plus swot_competitors (rows 1 to 3 fixed: Aidacare, ILS, Country Care Group (incl. KCare); row 4 open with company and website) saved through save_swot_competitor. Its 5 checks: our best seller and at least one competitor product, then a point in each box with a source. Manager and group pages show each category's SWOT status to the team.
- cpb-backend.js: reads the Supabase tables, builds the records the page uses, saves through save_product, save_category and save_settings, and runs the sign-in dialog.
- supabase/schema.sql: every table, the access rules and the save functions.
- Team list: the members table. Only those emails see or change team-only data.

## Before finishing any change

- Test every button, empty data, a failed load, mobile width and the browser console. Fix all errors before finishing.
- Then list exactly what changed, in plain English.
