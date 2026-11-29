# CrazyJackUtils v2026.48.7

## Added

- **Pick a kind of vendor.** The shift-click menu has a new **Vendor type** column: **General goods**, **Trade goods** and **Reagents**. The window lists them under **Nearest vendor types**, and `/tf nearest general`, `/tf nearest trade` and `/tf nearest reagents` work from chat. **Vendor** still finds any vendor.

## Fixed

- **The right flight master in Riverglades.** QuestieDB has no flags for some NPCs in the new zones, including both Riverglades flight masters, so they were skipped and a flight master from somewhere else was chosen. Target Finder now reads the NPC's title when there are no flags, for flight masters, stable masters, bankers, auctioneers, innkeepers and trade, general and reagent vendors. It only does this for NPCs that QuestieDB lists as friendly to a faction, so the other faction's flight master is still left out.
- **Shared find lists keep their order.** The macro tries mobs in list order, so the order is the priority. **Add to mine** now puts the shared mobs at the front of your list, in the sender's order, followed by the rest of yours. Before, they went on the end, where they could be left out of the macro. **Replace mine** is unchanged.

## Good to know

- **Dalaran has nothing nearby to find.** Forever's City of Dalaran is an instance-style zone. QuestieDB knows almost none of its NPCs, has no map for it, and the game doesn't tell addons where you are inside it.
- Kinds of vendor are matched by the NPC's title, so they work on English clients only, like the trainers.
