extends "res://test/purse.gd"
func _ready():
	await w(1); main = get_parent(); await decks(); Lang.use("es"); Game.profile["last"] = Cards.list_decks()[0].name; Game.profile["style"] = "propio"; Game.profile["c1"] = "f04438"; Game.profile["c2"] = "5a1fa8"; main.home(); await w(2); main.screen.go(0); await w(1); await shot("ho0"); main.screen.go(2); await w(1); await shot("ho2a")
	var u := "https://cards.scryfall.io/art_crop/front/b/3/b330c216-4c1f-4318-8add-20b766afd94c.jpg"; var e := await Cards.load_web(u, "mat"); print("tapete: ", e); Game.set_look("mat", u); var u2 := "https://cards.scryfall.io/png/front/b/3/b330c216-4c1f-4318-8add-20b766afd94c.png"; print("reverso: ", await Cards.load_web(u2, "back")); Game.set_look("back", u2); await w(1.5); ok(main.screen._looked[2] and main.screen._looked[3], "se ve sin salir"); await shot("ho2b")
	Game.profile["style"] = "oceano"; main.home(); await w(1.5); await shot("ho2c"); print("FIN"); get_tree().quit()
