# AltOrders

> **All rights reserved.** You may install AltOrders and use it for your own play. Copying, changing or reusing its code, designs, artwork or texts, or uploading it anywhere else, is not allowed without written permission. See [LICENSE](LICENSE).

An addon for **World of Warcraft: Forever**: work orders between your own characters. Ask one of your characters to craft something, and AltOrders finds the materials on all of them, gives each one its part and guides you through it when you log in.

## What it does
- **Order from any character:** every recipe your characters know in one place, sorted by profession, stat, type or slot, with the character who makes it. Put what you want on a list and send it.
- **Find it fast:** filter by level, sort by what's cheapest to make, worth most or brings the most profit (prices from Auctionator's last scan), hide the categories you don't care about.
- **Materials from everywhere:** it knows what every character has in its bags, bank and mail. What's missing is mailed by another character, gathered, bought or made: you can change how.
- **The board:** what to do now, what you're waiting for, what's in the mail and what's finished. Everything one character makes for another is one order.
- **One trip for all orders:** fetch the materials for all of them, craft everything, mail everything.
- **At the mailbox and the vendor:** it packs the letters, and shows you what to buy and how many. Nothing is mailed, bought or crafted without your click.
- **A small panel** with the next steps beside your game.

## Works better with
- **ForeverDB** (recipes, vendors, where materials come from): get it, most of the above needs it.
- **EverArrow** leads you to each stop, **EyeKneed** knows farming loops, mailboxes and vendors, **Questicus** can take the steps into its own route.

## Using it
- `/altorders` or `/ao` - the window
- `/ao new` - a new order, `/ao orders` - all orders
- `/ao pause`, `/ao stop` - the route
- `/ao panel`, `/ao minimap` - show or hide the small panel and the minimap button

Open each crafter's profession windows once, so AltOrders can read the recipes.

## Repository
- `AltOrders/` - the addon folder (install it as `Interface\AddOns\AltOrders`).
- `.pkgmeta` - packaging for CurseForge; `.github/workflows/` - a syntax check on every push and a release workflow run by hand.

## Copyright
Copyright (c) 2026 Fatedfr. All rights reserved. This is not open source: see [LICENSE](LICENSE).
