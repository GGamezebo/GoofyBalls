class_name BotLevelChoice
extends Resource

## Bot difficulty of «Против AI», picked on the results screen (runtime only, kept while the game runs,
## never saved). Other modes and scenarios set the level in their own `MatchSetup`
## (`SlotSetup.bot_level`) and never read this.

## 1…`AiLevelSet.count()`; 0 = not picked yet (the level set's default).
var level: int = 0
