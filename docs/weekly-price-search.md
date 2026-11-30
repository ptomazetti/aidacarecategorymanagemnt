# Weekly price search: rules to paste into the prompt

From David Owen's steps (step 6b, Paula 27 Nov 2026). Pricing by state added by Paula on 30 Nov 2026. This text goes in the weekly price search prompt, not in the site code.
It matches the board's Supabase tables, so each result can be added as one row.

## Search rules for competitor prices

- Advertised prices: check the competitor products and URLs already on the board for each product (`product_competitors` and `competitor_prices`) and our products on retailer websites (`online_prices`).
- Search by product name, not SKU, so variants and range changes are picked up.
- Prices GST-free, as they are. Do not add GST.
- Australian websites only. Exclude second-hand and marketplace sites such as eBay, Gumtree and Facebook Marketplace.
- If a price or freight cost cannot be found, write "Not found". Never estimate.
- Change check: compare with last week. Report what changed on each page: price, technical specifications, features and benefits. Check each competitor's category page for new products of this type.

## Pricing by state: the top websites in each state (Paula, 30 Nov 2026)

- States: NSW, VIC and QLD. Search as a customer in that city and get the delivered price to these postcodes: Sydney 2001 (NSW), Melbourne 3001 (VIC), Brisbane 4001 (QLD).
- For each competitor product, search Google for its name as a customer in that state and take the top 5 Australian websites that sell it. This is a new search each time: include websites that are not on the board yet.
- For each website: product price, freight to that postcode and total delivered price. Rank by total delivered price.
- A website that is not on the board yet for that competitor product (not in `competitor_prices` for the same product_id and competitor_no) still gets its state rows, and also gets one "Add website" suggestion (below). It is not counted on the site until Paula approves it.
- Batch: the board has about 276 competitor products, too many for one run. Each run takes the 20 competitor products checked longest ago (never checked first), using the batch query below. Next week's run carries on from there.

Batch query:

```sql
select pc.product_id, p.name as our_product, pc.competitor_no, pc.competitor_name, max(h.check_date) as last_checked
from product_competitors pc
join products p on p.product_id = pc.product_id and not p.discontinued
join categories c on c.category_id = p.category_id
left join competitor_price_history h on h.product_id = pc.product_id and h.competitor_no = pc.competitor_no
group by pc.product_id, p.name, pc.competitor_no, pc.competitor_name, c.sort_order, p.sort_order
order by max(h.check_date) nulls first, c.sort_order, p.sort_order, pc.competitor_no
limit 20;
```

## Output: one row per product, competitor, website and state

Add every row to `competitor_price_history`. Never update or delete old rows: the site uses the latest check and keeps the rest as history.

| Column | What to put in it |
|---|---|
| check_date | Date of this check, YYYY-MM-DD |
| product_id | Our product on the board (`products.product_id`) |
| competitor_no | The competitor slot on the board for this product (`product_competitors.competitor_no`) |
| competitor_product | Competitor product name as shown on the page |
| website | Website name, e.g. Country Care |
| url | Product page link |
| state | NSW, VIC or QLD |
| postcode | 2001, 3001 or 4001 |
| product_price | Product price, GST-free, empty if not found |
| freight | Freight to that postcode, 0 if free, empty if not found |
| delivered_price | product_price + freight, empty if either is not found |
| found | false when the price was "Not found", otherwise true |
| note | Anything a person should know, e.g. "Sale, was $1,299" or "Does not deliver to QLD" |

## New websites: one suggestion each

For a website found in the top 5 that is not on the board for that competitor product, add one row to `suggestions`, unless a suggestion for the same product_id, competitor_no and website already exists (any status):

| Column | What to put in it |
|---|---|
| product_id | Our product on the board |
| competitor_no | The competitor slot on the board |
| kind | Add website |
| suggested_website | Website name |
| suggested_url | Product page link |
| comment | Where it was found, e.g. "Found in the NSW search on 4 Dec 2026, delivered $1,090" |
| suggested_by | Weekly price search |
| status | Pending |

Paula approves or rejects it on the Summary page. Approving adds the website to that competitor product.

## Changes since last week

Add one row to `price_changes` for each change found. The product shows a "Changed" or "New" flag for 8 days.

| Column | What to put in it |
|---|---|
| change_date | Date of this check |
| product_id | Our product on the board |
| product_name | Our product name |
| who | Competitor product name |
| website | Website name |
| state | State, for a price or freight change |
| change_type | Price, Freight, Specs, Features, Range or New product |
| old_price, new_price | For Price changes only |
| detail | What changed in plain words, e.g. "Weight now listed as 10.9 kg (was 11.2 kg)" or "New lightweight model in the category" |

## Scheduled task text

The scheduled task "Weekly price search, Category Management" (Fridays 7:46 am Sydney, a new session each time, Supabase connector) runs this. It replaced the old "Friday price check, Category Pricing Board", which updated the retired artifact board and was turned off on 30 Nov 2026. The session cannot see this repository, so the task text is this whole file followed by the paragraphs below:

> Weekly price search for Paula Tomazetti's Category Management site (https://ptomazetti.github.io/aidacarecategorymanagemnt/). The data is in her Supabase project xadsfuwovcdelnudttdr: use the Supabase connector and execute_sql. Run it unattended and do not ask questions. The old Claude artifact board is retired: do not read or write it.
>
> Follow every rule above. Shopify stores (URL contains /products/) can show a different price to WebFetch: also run WebSearch for the product name and site, and accept a new price only when both agree within $1, otherwise keep the old price with the note "Price not confirmed <date>". If a price moves more than 25%, keep the old price with the note "Check: page showed $X on <date>". Record sale prices with the note "Sale, was $X". Never add competitor products, never change product_competitors, and never add rows to competitor_prices yourself: new websites only go in as "Add website" suggestions.
>
> 1. Read products (not discontinued), product_competitors, competitor_prices and online_prices.
> 2. Advertised prices: for every competitor_prices and online_prices row with a url, oldest checked_on first, read the current price for the same size or type and update price (only when confirmed), note and checked_on = today.
> 3. Pricing by state: run the batch query and, for those 20 competitor products, search the top 5 websites in NSW, VIC and QLD. Add the rows to competitor_price_history. Never update or delete history rows.
> 4. Add an "Add website" suggestion for each new website, as described above.
> 5. Add each real change to price_changes, as described above.
> 6. If you run short of time, stop at a clean point and say how many are left. The next run picks up the oldest first.
> 7. Send Paula one short summary with SendUserMessage in simple Australian English, no em dashes: advertised prices checked, changed, not confirmed; competitor products searched by state, state rows added, Not found; new websites suggested; and any New product or Specs changes. Say which tool or website was unavailable, if any.
