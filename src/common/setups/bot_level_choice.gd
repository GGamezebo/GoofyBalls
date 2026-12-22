class_name BotLevelChoice
extends Resource

## Bot difficulty picked in the main menu for «Против AI» (runtime only, kept while the game runs,
## never saved). Other modes and scenarios set the level in their own `MatchSetup`
## (`SlotSetup.bot_level`) and never read this.

## 1…`AiLevelSet.count()`; 0 = not picked yet (the level set's default).
var level: int = 0
