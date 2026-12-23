# Starter pages

Pages the official MyBinder account (`@mybinder`) publishes so Discover isn't
empty at launch. The app labels them "MyBinder picks". They start with zero
likes and saves, and creator rankings leave them out.

One file per page. From a screenshot to Discover:

1. Find each card's exact printing in the live catalog and compare its picture
   with the screenshot. Watch for the same art as a jumbo card or a promo, and
   for the English and Japanese versions.
2. Write `<name>.json`: a new `id` (any UUID, never changed afterwards), title,
   tags, layout and the cards in pocket order, left to right, top to bottom.
   `name` is there to catch a wrong id.
3. `Backend/scripts/starter-pages.py check <name>`
4. Show Chris the page next to the screenshot. Someone else's design needs
   their permission first.
5. After Chris's yes, `Backend/scripts/starter-pages.py sql <name> ...` into a new
   migration. Merging it publishes the pages.

To change a page, edit its file and write another migration: it updates the page
and keeps its likes and saves.
