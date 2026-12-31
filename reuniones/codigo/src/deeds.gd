class_name Deeds
extends RefCounted
## Efectos menos corrientes. r es el Resolver que los está haciendo.

const RULES := [
	["d_punish", "(?:(each opponent|each player|target opponent|target player|that player|that opponent|defending player|its controller) ((?:loses|discards|sacrifices) [^.]*?)|deals (\\d+|x|one|two|three|four|five) damage to (each opponent|each player|target opponent|target player|that player|that opponent)) unless (?:they|that player|that opponent|he or she|the player) ((?!cast)[^.]+)"],
	["d_noatk", "creatures(?: your opponents control)? can't attack(?: you)?(?: or planeswalkers you control)? (?:this turn|until your next turn)"],
	["d_strip", "(target creature|permanents your opponents control|creatures your opponents control) loses? (hexproof|indestructible|shroud|flying)(?:(?:,? and |, )(hexproof|indestructible|shroud|flying))? (?:until end of turn|and can't have hexproof or shroud)(?: and can't have hexproof or shroud)?"],
	["d_nodmg", "prevent all combat damage that would be dealt (?:to and dealt by|by|to) (that creature|target [^.,]*?creature|~|it)(?: this turn)?"],
	["d_nome", "prevent all combat damage that would be dealt to you this turn"],
	["d_owners", "each creature deals (\\d+) damage to its controller"],
	["d_fabr", "@fabr"], ["d_echo", "@echo"], ["d_cumul", "@cumul"],
	["d_out", "remove target attacking creature(?: you control)? from combat(?: and untap it)?"],
	["d_giveq", "(target [^.,\"]+?|~|it|that creature|lands you control|creatures you control) gains? (?:([a-z ,]+?),? and )?\"([^\"]*)\"(?: until end of turn)?"],
	["d_bot", "put (target|up to one target|any number of target|up to (?:two|three|four|five) target) ([^.]*?)cards? from your graveyard on the bottom of your library"],
	["d_spread", "distribute (one|two|three|four|five|six|x|\\d+) \\+1/\\+1 counters among [^.]*"],
	["d_move", "move (a|any number of|all) (?:\\+1/\\+1 )?counters? from ([^.,]+?) onto ([^.,]+)"],
	["d_oracle", "if x is greater than or equal to the number of cards in your library, (?:you win the game|@win)"],
	["d_void", "choose an exiled card an opponent owns with a void counter on it\\. you may play it this turn without paying its mana cost"],
	["d_exnew", "exchange control of ~ and (?:up to one )?target creature an opponent controls"],
	["d_allgy", "(?:put|return) all creature cards from all graveyards (?:on)?to the battlefield under your control"],
	["d_rest", "choose up to (one|two|three) creatures, then destroy the rest"],
	["d_ani", "(each noncreature artifact|all lands|lands|artifacts) you control becomes? (?:an? )?(\\d+)/(\\d+)[^.]*?(?: until end of turn)?(?=\\.|$)|artifacts you control become artifact creatures with base power and toughness (\\d+)/(\\d+) until end of turn"],
	["d_gifts", "target opponent chooses (one|two) of those cards\\. put (?:the chosen cards|that card) into your (graveyard|hand) and the rest into your (hand|graveyard)"],
	["d_exhume", "each player puts a creature card from their graveyard onto the battlefield"],
	["d_ozo", "you may move all counters from ~ onto target creature"],
	["d_tutorfoe", "search target opponent's library for a card and exile it"],
	["d_ending", "(?:you may )?put (?:any number of|up to (?:one|two|three)|an?) (creature|permanent|land|artifact|enchantment|planeswalker) cards? from your hand onto the battlefield"],
	["d_powdraw", "(?:its controller may |you may )?draws? a card if its power is (?:(\\d+) or greater|greater than each other creature's power)"],
	["d_perm", "each creature that convoked ~ connives"],
	["d_wheelie", "(each player |target player |each opponent )?(?:you )?(?:discards?|shuffles?) (?:all )?(?:the cards|their hand|your hand)(?: (?:in|from) (?:their|your) hand)?(?: into (?:their|your) library)?, then draws? that many cards(?: (plus|minus) one)?"],
	["d_thirst", "discard two cards unless you discard an? ([a-z ]+?) card"],
	["d_veil", "you and permanents you control gain hexproof from ([a-z]+)(?: and from ([a-z]+))? until end of turn"],
	["d_ardenn", "you may attach any number of auras and equipment you control to target permanent(?: or player)?"],
	["d_become", "(?:you may have )?([a-z ]+?) you control become (\\d+)/(\\d+) ([a-z ]+?) creatures(?: in addition to their other types)?(?: until end of turn)?"],
	["d_energy", "sacrifice that token unless you pay an amount of \\{e\\} equal to its mana value"],
	["d_rad", "(each player|each opponent|target player|target opponent|that player|defending player|you)(?: each)? gets? (an?|one|two|three|four|five|x|\\d+|that many) rad counters?"],
	["d_shufy", "(its owner|target player|each player|that player|target opponent) shuffles their graveyard into their library"],
	["d_frozen", "(target [^.,]*?|that creature|that permanent|those creatures|it) (?:doesn't|don't) untap during (?:its|their) controller's next untap step"],
	["d_disc2", "discard any cards then draw that many"],
	["d_setbase", "([a-z]+s) you control have base power and toughness (\\d+)/(\\d+) until end of turn"],
	["d_must", "(target creature|creatures your opponents control|creatures? target (?:player|opponent) controls?|each creature an opponent controls|~|it) attacks? (?:this turn|each combat|this combat)(?: if able)?"],
	["d_kindpump", "it gets \\+1/\\+0 until end of turn for each other attacking creature that shares a creature type with it"],
	["d_cmdin", "you may put a commander you own from the command zone onto the battlefield"],
	["d_opps", "(?:it|~) deals that much damage to each other opponent"],
	["d_theytap", "(?:they|that player|its controller|its owner) may tap that (?:permanent|creature|artifact)"],
	["d_exborn", "exile it(?= and put an? \\+1/\\+1 counter)"],
	["d_kindred", "choose a creature type\\. destroy all creatures that aren't of the chosen type"],
	["d_alsotype", "that creature is an? ([a-z]+) in addition to its other types"],
	["d_eachnon", "each non-?([a-z]+) creature gets -(x|\\d+)/-(x|\\d+) until end of turn"],
	["d_destif", "destroy all other creatures if its power is exactly (\\d+)"],
	["d_onebott", "put one of them into your hand, put one of them on the bottom of your library, and exile one of them"],
]

static func word(w: String) -> int:
	return int(w) if w.is_valid_int() else int(Watch.NUM.get(w, 1))

static func run(r, k: String, m: PackedStringArray) -> bool:
	var key := Game._turn_key()
	match k:
		"d_theytap":
			var f := Game.find_any(str(r.born))
			r.did = false
			if not f.is_empty() and not f[1].get("t", false) and f[0] != Game.pid:
				var v = await Game.ask_other(f[0], "tap", {"u": str(r.born), "src": {"s": r.src.get("s", ""), "n": r.src.get("n", "")}})
				if v == null:
					v = await r._pick_one(Lang.x("¿%s gira %s?") % [Game.pname(f[0]), Cards.display_name(f[1].s, f[1].n)], [Lang.x("Sí, la gira")], true, "No la gira") != ""
				r.did = v
		"d_exborn":
			for p in Game.players():
				if Game.state(p).get("zones", {}).get("gy", []).any(func(c): return c.u == str(r.born)):
					r._send(p, {"act": "exgy", "u": [str(r.born)]})
		"d_kindred":
			var st := {"k": "", "open": true}
			var had: Array = r.t.get_children()
			r.t._kin_dialog("¿Qué tipo de criatura eliges?", func(x): st.k = str(x))
			var box: Array = r.t.get_children().filter(func(c): return not had.has(c))
			while st.k == "" and box.any(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion()):
				await r.get_tree().process_frame
			if st.k != "":
				Game.say("elige %s." % Kin.shown(st.k))
				for p in Game.players():
					var u: Array = Game.state(p).get("zones", {}).get("bf", []).filter(func(c): return Game.is_creature(c) and not Watch._types(c).to_lower().contains(st.k.to_lower()) and not Watch._types(c).contains("Changeling") and not Combat.has(c, "indestructible")).map(func(c): return c.u)
					if u.size() > 0:
						r._send(p, {"act": "gy", "u": u})
		"d_alsotype":
			for x in r.last:
				r._send(x[0], {"act": "aty", "u": [x[1].u], "ty": m[1].capitalize(), "perm": true})
		"d_eachnon":
			var n: int = await r._x() if m[2] == "x" else int(m[2])
			if n > 0:
				for x in r._table("creature"):
					if Watch._types(x[1]).to_lower().contains(m[1]):
						continue
					if Combat.pt(x[1]).y <= n:
						r._send(x[0], {"act": "gy", "u": [x[1].u]})
					elif x[0] == Game.pid:
						Game.grant([x[1].u], -n, -n, [], false)
		"d_destif":
			var f := Game.find(str(r.src.get("u", "")))
			if not f.is_empty() and Combat.pt(f[2]).x == int(m[1]):
				for p in Game.players():
					var u: Array = Game.state(p).get("zones", {}).get("bf", []).filter(func(c): return Game.is_creature(c) and c.u != f[2].u and not Combat.has(c, "indestructible")).map(func(c): return c.u)
					if u.size() > 0:
						r._send(p, {"act": "gy", "u": u})
		"d_noatk":
			for p in Game.players():
				if p != Game.pid or not m[0].contains("opponents"):
					r._send(p, {"act": "noatk", "you": Game.pid if m[0].contains("attack you") else ""})
		"d_strip":
			var kw: Array = [m[2]] + ([m[3]] if m[3] != "" else [])
			if m[1].begins_with("target"):
				for x in await r._one(m[1], "¿A cuál?"):
					r._send(x[0], {"act": "strip", "u": [x[1].u], "kw": kw})
			else:
				for p in r.t._opponents():
					var u: Array = Game.state(p).zones.bf.filter(func(c): return m[1].begins_with("perm") or Game.is_creature(c)).map(func(c): return c.u)
					r._send(p, {"act": "strip", "u": u, "kw": kw})
		"d_nodmg":
			var l: Array = r.last if m[1] in ["that creature", "it"] else (r._me().map(func(u): return [Game.pid, Game.find(u)[2]]) if m[1] == "~" else await r._one(m[1], "¿A cuál?"))
			for x in l:
				r._send(x[0], {"act": "nodmg", "u": [x[1].u], "how": "both" if m[0].contains("to and") else ("by" if m[0].contains("dealt by") else "to")})
		"d_nome":
			Game.set_me({"fogme": key})
			Game.say("no recibe daño de combate este turno.")
		"d_punish":
			# cada uno elige en su pantalla: lo malo o lo que lo evita
			var who: Array = await r._who(m[1] if m[1] != "" else m[4])
			var bad := Resolver.second(m[2]) if m[1] != "" else "lose %d life" % (int(m[3]) if m[3].is_valid_int() else (await r._x() if m[3] == "x" else word(m[3])))
			if bad.begins_with("lose"):
				bad = "you " + bad
			var eff: String = Resolver.second(Combat.rx("^(sacrifice|discard|pay|lose|draw|mill)\\b").sub(m[5], "$1")) + " or " + bad
			for p in who:
				if p == Game.pid:
					var keep: Array = [r.src, r.cur]
					await r.run(r.src, eff)
					r.src = keep[0]
					r.cur = keep[1]
				else:
					r._send(p, {"act": "eff", "eff": eff})
		"d_pact":
			var seen := {}
			while Game.me.zones.lib.size() > 0:
				var c: Dictionary = Game.me.zones.lib[0]
				Game.move([c.u], "ex")
				if seen.has(c.n):
					r.t.show_toast("Se repite %s: se acabó" % c.n)
					break
				seen[c.n] = true
				if await r._pick_one(Lang.x("¿Te quedas %s?") % Cards.display_name(c.s, c.n), [Lang.x("A la mano")], true, "Seguir exiliando") != "":
					Game.move([c.u], "hand")
					break
		"d_vault":
			while true:
				var top: Array = Game.me.zones.lib.slice(0, 5)
				if await r._pick_one(Lang.x("Arriba: %s") % ", ".join(top.map(func(c): return Cards.display_name(c.s, c.n))), [Lang.x("Pagar 1 vida y ver otras cinco")], true, "Quedarme con estas") == "":
					var ids: Array = top.map(func(c): return c.u)
					Game.shuffle_library()
					Game.move(ids, "lib", {"quiet": true})
					r.t.show_toast("Puedes ordenarlas con «Mirar las de arriba»")
					break
				Game.set_life(int(Game.me.life) - 1)
				Game.move(top.map(func(c): return c.u), "lib", {"bottom": true, "quiet": true})
		"d_rack":
			var l: Array = await r.cards("¿Cuáles cambias?", Game.me.zones.hand.map(func(c): return [Game.pid, c]), 99)
			if l.size() > 0:
				Game.move(l.map(func(x): return x[1].u), "ex", {"fd": true, "quiet": true})
				Game.top_to(l.size(), "hand")
				var ids: Array = l.map(func(x): return x[1].u)
				var order: Array = []
				while ids.size() > 1:
					var got: Array = await r.cards("¿Cuál queda más arriba?", ids.map(func(u): return [Game.pid, Game.find(u)[2]]))
					if got.is_empty():
						break
					order.append(got[0][1].u)
					ids.erase(got[0][1].u)
				order.append_array(ids)
				order.reverse()
				for u in order:
					Game.move([u], "lib", {"quiet": true})
		"d_iter":
			r.last = Game.me.zones.lib.slice(0, 3).map(func(c): return [Game.pid, c])
			await run(r, "d_onebott", m)
		"d_home":
			for p in Game.players():
				r._send(p, {"act": "home"})
		"d_recruit":
			Game.draw_cards(1)
			var l: Array = await r.cards("¿Qué descartas?", Game.me.zones.hand.map(func(c): return [Game.pid, c]))
			if l.size() > 0:
				Game.move([l[0][1].u], "gy")
				if not Watch._types(l[0][1]).contains("Land"):
					await r._token("1/1 white human soldier creature", 1)
		"d_wheelie":
			for p in await r._who(m[1]):
				var h: Array = Game.me.zones.hand if p == Game.pid else []
				var n: int = h.size() if p == Game.pid else int(Game.state(p).get("n_hand", 0))
				var more: int = {"plus": 1, "minus": -1}.get(m[2], 0)
				var back: bool = m[0].contains("shuffle")
				if p != Game.pid:
					r._send(p, {"act": "newhand", "n": maxi(0, n + more), "lib": back})
				else:
					Game.obey({"act": "newhand", "n": maxi(0, n + more), "lib": back})
		"d_thirst":
			var l: Array = Game.me.zones.hand.map(func(c): return [Game.pid, c])
			var one: Array = await r.cards(Lang.x("Descarta una de este tipo (%s), o pasa y descarta dos") % m[1], l.filter(func(x): return More.fits(x[1], m[1], "")))
			if one.is_empty():
				one = await r.cards("¿Cuáles dos descartas?", l, 2)
			Game.move(one.map(func(x): return x[1].u), "gy")
		"d_veil":
			Game.set_me({"hxc": [key, [Aura.COL.get(m[1], ""), Aura.COL.get(m[2], "")]]})
			Game.say("tiene antimaleficio de esos colores este turno.")
		"d_ardenn":
			var l: Array = Game.me.zones.bf.filter(func(c): return Combat.rx("Aura|Equipment").search(Watch._types(c)) != null).map(func(c): return [Game.pid, c])
			var got: Array = await r.cards("¿Qué auras y equipos mueves?", l, 99)
			if got.size() > 0:
				for x in await r._one("target permanent", "¿A cuál los anexas?"):
					Game.attach(got.map(func(g): return g[1].u), x[1].u)
		"d_become":
			var p := int(m[2])
			var q := int(m[3])
			var l: Array = Game.me.zones.bf.filter(func(c): return More.fits(c, More.one(m[1]), "") or m[1].contains("treasure") and c.n in ["Tesoro", "Treasure"])
			if m[0].begins_with("you may") and await r._pick_one("¿Lo haces?", [Lang.x("Sí")], true, "No") == "":
				return true
			Game.edit(l.map(func(c): return c.u), func(c):
				c["bt"] = [p, q]
				c["aty"] = (str(c.get("aty", "")) + " " + m[4].capitalize() + " Creature").strip_edges())
		"d_energy":
			for u in r.fresh:
				var f := Game.find(u)
				if f.is_empty():
					continue
				var v := int(Cards.db.get(str(f[2].get("s", "")), {}).get("cmc", 0))
				if int(Game.me.energy) >= v and await r._pick_one(Lang.x("¿Pagas %d de energía por %s?") % [v, f[2].n], [Lang.x("Pagar")], true, "No: se sacrifica") != "":
					Game.stat("energy", -v)
				else:
					Game.move([u], "gy", {"sac": true})
		"d_rad":
			var n: int = maxi(1, await r._amount(m[2]))
			for p in await r._who(m[1]):
				r._send(p, {"act": "rad", "n": n})
		"d_firebend":
			var fm := Combat.rx("firebending (\\d+|x)").search(Combat.text(r.src))
			var n: int = int(fm.get_string(1)) if fm and fm.get_string(1).is_valid_int() else maxi(0, Combat.pt(Game.find(r.src.u)[2] if not Game.find(r.src.u).is_empty() else r.src).x)
			for i in n:
				Game.mark()
				Purse.earn(["R"])
			Game._commit()
			Game.say("suma %d de maná rojo." % n)
		"d_omnath":
			if Game.me.zones.lib.is_empty():
				return true
			var c: Dictionary = Game.me.zones.lib[0]
			var pips: int = Combat.rx("\\{[^}]*[WUBRG][^}]*\\}").search_all(str(Cards.db.get(str(c.s), {}).get("mana", ""))).size()
			if pips >= 3 and await r._pick_one(Lang.x("Arriba está %s: ¿la enseñas por tres manás?") % Cards.display_name(c.s, c.n), [Lang.x("Enseñarla")], true, "No") != "":
				Game.reveal([c], "la de arriba")
				Game.mark()
				var cols: String = "".join(Watch._colors(c))
				Purse.earn([cols, cols, cols])
				Game._commit()
			Game.move([c.u], "hand")
		"d_choco":
			var n: int = maxi(1, r.tally)
			var top: Array = Game.me.zones.lib.slice(0, n).map(func(c): return [Game.pid, c])
			var got: Array = await r.cards("¿Cuál a la mano?", top)
			var left: Array = top.filter(func(x): return got.is_empty() or x[1].u != got[0][1].u)
			r._put(got.map(func(x): return x[1].u), "hand")
			var lands: Array = left.filter(func(x): return Watch._types(x[1]).contains("Land"))
			var on: Array = await r.cards("¿Qué tierras entran giradas?", lands, 99) if lands.size() > 0 else []
			Game.move(on.map(func(x): return x[1].u), "bf", {"put": true, "tapped": true})
			var out: Array = left.map(func(x): return x[1].u).filter(func(u): return not on.any(func(x): return x[1].u == u))
			if out.size() > 0:
				Game.move(out, "gy")
		"d_okinec":
			for c in Game.me.zones.bf.filter(Game.is_creature):
				var f: Dictionary = c.x if c.has("x") else Cards.face(str(c.s), int(c.get("f", 0)))
				var gap: int = Combat.pt(c).x - Combat.base(c, Vector2i(Combat.num(f.get("p", "")), 0)).x
				if gap > 0:
					Game.counter([c.u], "+1/+1", r._more_of("+1/+1", gap))
		"d_shufy":
			var who: Array = [Game.pid] if m[1] == "its owner" else await r._who(m[1])
			for p in who:
				if p == Game.pid:
					Game.move(Game.me.zones.gy.map(func(c): return c.u), "lib", {"quiet": true})
					Game.shuffle_library()
				else:
					r._send(p, {"act": "eff", "eff": "shuffle your graveyard into your library"})
		"d_frozen":
			var l: Array = await r._one(m[1], "¿Cuál no se endereza?") if m[1].begins_with("target") else r.last
			for x in l:
				r._send(x[0], {"act": "nu1", "u": [x[1].u]})
		"d_disc2":
			var got: Array = await r.cards("¿Qué descartas? (hasta dos)", Game.me.zones.hand.map(func(c): return [Game.pid, c]), 2)
			if got.size() > 0:
				Game.move(got.map(func(x): return x[1].u), "gy")
				Game.draw_cards(got.size())
		"d_setbase":
			var p := int(m[2])
			var q := int(m[3])
			Game.edit(Game.me.zones.bf.filter(func(c): return Game.is_creature(c) and More.fits(c, More.one(m[1]), "")).map(func(c): return c.u), func(c): c["bt"] = [p, q])
		"d_must":
			if m[1] in ["~", "it"]:
				Game.edit(r._me(), func(c): c["ma"] = key)
			elif m[1] == "target creature":
				for x in await r._one(m[1], "¿Cuál tiene que atacar?"):
					r._send(x[0], {"act": "must", "u": [x[1].u]})
			else:
				for p in (await r._who("target player") if m[1].contains("target") else r.t._opponents()):
					r._send(p, {"act": "must", "u": Game.state(p).zones.bf.filter(Game.is_creature).map(func(c): return c.u)})
		"d_kindpump":
			var f := Game.find(str(r.born))
			if not f.is_empty():
				var own: Array = Watch._types(f[2]).get_slice("—", 1).strip_edges().split(" ", false)
				var n: int = Game.me.zones.bf.filter(func(c): return c.has("atk") and c.u != f[2].u and Array(own).any(func(w): return Watch._types(c).get_slice("—", 1).contains(w))).size()
				if n > 0:
					Game.grant([f[2].u], n, 0, [], false)
		"d_owners":
			for p in Game.players():
				var n: int = Game.state(p).zones.bf.filter(Game.is_creature).size() * int(m[1])
				if n > 0:
					r._send(p, {"act": "life", "n": -n, "dmg": true})
		"d_fabr":
			var fm := Combat.rx("fabricate (\\d+)").search(Combat.text(r.src))
			var n := int(fm.get_string(1)) if fm else 1
			if await r._pick_one("¿Qué haces?", [Lang.x("Contadores +1/+1"), Lang.x("Fichas de Servo")], false) == Lang.x("Contadores +1/+1"):
				Game.counter(r._me(), "+1/+1", r._more_of("+1/+1", n))
			else:
				await r._token("1/1 colorless servo artifact creature", n)
		"d_echo":
			var f := Game.find(r.src.u)
			if f.is_empty() or f[0] != "bf" or f[2].get("ec", false):
				return true
			Game.edit([r.src.u], func(c): c["ec"] = true)
			var em := Combat.rx("echo[ —]+((?:\\{[^}]+\\})+)").search(Combat.text(r.src))
			await _or_sac(r, em.get_string(1) if em else "")
		"d_cumul":
			var f := Game.find(r.src.u)
			if f.is_empty() or f[0] != "bf":
				return true
			Game.counter([r.src.u], "edad", 1)
			var n := int(Game.find(r.src.u)[2].get("c", {}).get("edad", 1))
			var cm := Combat.rx("cumulative upkeep[ —]+(?:((?:\\{[^}]+\\})+)|pay (\\d+) life)").search(Combat.text(r.src))
			if cm and cm.get_string(2) != "":
				await _or_sac(r, "%d life" % (int(cm.get_string(2)) * n))
			else:
				await _or_sac(r, cm.get_string(1).repeat(n) if cm else "")
		"d_out":
			for x in await r.cards("¿Cuál sale del combate?", Game.me.zones.bf.filter(func(c): return c.has("atk")).map(func(c): return [Game.pid, c])):
				Game.edit([x[1].u], func(c):
					c.erase("atk")
					c.t = false, "saca a %s del combate.")
		"d_giveq":
			var l: Array = []
			if m[1] in ["~", "it", "that creature"]:
				l = [] if m[1] != "~" and r.missed else r.last if m[1] != "~" and r.last.size() > 0 else r._me().map(func(u): return [Game.pid, Game.find(u)[2]])
			elif m[1].ends_with("you control") and not m[1].begins_with("target"):
				l = Game.me.zones.bf.filter(func(c): return Watch._types(c).contains("Land") if m[1].begins_with("lands") else Game.is_creature(c)).map(func(c): return [Game.pid, c])
			else:
				l = await r._one(m[1], "¿A cuál?")
				r.last = l
			var txt: String = m[3].left(1).to_upper() + m[3].substr(1).trim_suffix(",")
			for x in l:
				r._send(x[0], {"act": "lend", "perm": not m[0].contains("until end of turn") and not r.cur.contains("until end of turn"), "u": [x[1].u], "tx": txt + ("" if txt.ends_with(".") else "."), "ab": txt.contains(":"), "kw": More.kws(m[2])})
		"d_bot":
			var l: Array = Game.me.zones.gy.filter(func(c): return More.fits(c, m[2].strip_edges(), "")).map(func(c): return [Game.pid, c])
			var got: Array = await r.cards("¿Cuál va al fondo?", l, 99 if m[1].begins_with("any") else (word(m[1].get_slice(" ", 2)) if m[1].begins_with("up to") else 1))
			Game.move(got.map(func(x): return x[1].u), "lib", {"bottom": true})
		"d_spread":
			var n: int = await r._amount(m[1])
			for i in n:
				var x: Array = await r._one("target creature you control", "Contador %d de %d: ¿a quién?" % [i + 1, n])
				if x.is_empty():
					break
				Game.counter([x[0][1].u], "+1/+1", 1)
		"d_move", "d_ozo":
			var own: Array = Game.me.zones.bf.filter(func(c): return c.get("c", {}).size() > 0).map(func(c): return [Game.pid, c])
			var from: Array = r._me().map(func(u): return [Game.pid, Game.find(u)[2]]) if k == "d_ozo" or m[2] in ["~", "it"] else await r.cards("¿De cuál los quitas?", own)
			if from.is_empty() or from[0][1].get("c", {}).is_empty():
				return true
			var to: Array = r._me().map(func(u): return [Game.pid, Game.find(u)[2]]) if k == "d_move" and m[3] in ["~", "it"] else await r.cards("¿A cuál los pones?", Game.me.zones.bf.filter(func(c): return c.u != from[0][1].u).map(func(c): return [Game.pid, c]))
			if to.is_empty():
				return true
			var had: Dictionary = from[0][1].c.duplicate()
			for kind in had:
				var n := int(had[kind])
				if k == "d_move" and m[1] != "all":
					n = clampi(1 if m[1] == "a" else await r.number("¿Cuántos contadores?", n), 0, n)
				if n > 0:
					Game.counter([from[0][1].u], kind, -n)
					Game.counter([to[0][1].u], kind, n)
				if k == "d_move" and m[1] == "a":
					break
		"d_oracle":
			var v: int = maxi(0, More.value("your devotion to blue", r.src)) if Combat.text(r.src).contains("devotion to blue") else await r._x()
			if v >= Game.me.zones.lib.size():
				await r._spec("win")
		"d_void":
			var l: Array = []
			for p in r.t._opponents():
				for c in Game.state(p).zones.ex:
					if int(c.get("c", {}).get("vacío", 0)) > 0:
						l.append([p, c])
			for x in await r.cards("¿Cuál juegas gratis?", l):
				r._send(x[0], {"act": "takeex", "u": [x[1].u], "who": Game.pid, "to": "hand"})
				r.t.show_toast("La tienes en la mano: este turno lánzala con «Sin pagar»")
		"d_exnew":
			var l: Array = await r._one("target creature an opponent controls", "¿Por cuál la cambias?")
			if l.size() > 0 and r._me().size() > 0:
				r.last = l
				r._send(l[0][0], {"act": "take", "u": [l[0][1].u], "who": Game.pid})
				Game.give(r.src.u, l[0][0])
		"d_allgy":
			for p in Game.players():
				var u: Array = Game.state(p).zones.gy.filter(func(c): return Watch._types(c).contains("Creature")).map(func(c): return c.u)
				if p == Game.pid:
					Game.move(u, "bf", {"put": true})
				elif u.size() > 0:
					r._send(p, {"act": "takeex", "u": u, "who": Game.pid, "to": "bf"})
		"d_rest":
			var all: Array = []
			for p in Game.players():
				for c in Game.state(p).zones.bf:
					if Game.is_creature(c):
						all.append([p, c])
			var keep: Array = (await r.cards("¿Cuáles se salvan?", all, word(m[1]))).map(func(x): return x[1].u)
			for p in Game.players():
				var u: Array = all.filter(func(x): return x[0] == p and not keep.has(x[1].u) and not Combat.has(x[1], "indestructible")).map(func(x): return x[1].u)
				if u.size() > 0:
					r._send(p, {"act": "gy", "u": u})
		"d_ani":
			var p := int(m[2]) if m[2] != "" else int(m[4])
			var q := int(m[3]) if m[3] != "" else int(m[5])
			var lands := m[1].contains("lands")
			Game.edit(Game.me.zones.bf.filter(func(c): return (Watch._types(c).contains("Land") if lands else Watch._types(c).contains("Artifact")) and not (m[1].contains("noncreature") and Game.is_creature(c))).map(func(c): return c.u), func(c): c["bt"] = [p, q])
		"d_gifts":
			# el rival elige: se le pregunta en su pantalla
			var who: Array = await r._who("target opponent")
			var l: Array = r.last.filter(func(x): return x[0] == Game.pid)
			if who.is_empty() or l.is_empty():
				return true
			Game.reveal(l.map(func(x): return x[1]), "las cartas a elegir", "")
			var got: Array = await r.cards(Lang.x("%s elige %d (díselo)") % [Game.pname(who[0]), word(m[1])], l, word(m[1]))
			var u: Array = got.map(func(x): return x[1].u)
			r._put(u, m[2])
			r._put(l.map(func(x): return x[1].u).filter(func(x): return not u.has(x)), m[3])
		"d_exhume":
			for p in Game.players():
				r._send(p, {"act": "eff", "eff": "return a creature card from your graveyard to the battlefield"}) if p != Game.pid else null
			for x in await r.cards("¿Cuál vuelve?", Game.me.zones.gy.filter(func(c): return Watch._types(c).contains("Creature")).map(func(c): return [Game.pid, c])):
				Game.move([x[1].u], "bf", {"put": true})
		"d_tutorfoe":
			for p in await r._who("target opponent"):
				r.t.browse(p, "lib", 0)
		"d_ending":
			var l: Array = Game.me.zones.hand.filter(func(c): return Watch._types(c).to_lower().contains(m[1]) or m[1] == "permanent" and Combat.rx("Instant|Sorcery").search(Watch._types(c)) == null).map(func(c): return [Game.pid, c])
			var mx := Combat.rx("up to (one|two|three)").search(m[0])
			var got: Array = await r.cards("¿Cuáles pones en la mesa?", l, word(mx.get_string(1)) if mx else (99 if m[0].contains("any number") else 1))
			Game.move(got.map(func(x): return x[1].u), "bf", {"put": true})
		"d_powdraw":
			var f := Game.find_any(str(r.born))
			if f.is_empty():
				return true
			var pw := Combat.pt(f[2]).x
			var ok := false
			if m[1] != "":
				ok = pw >= int(m[1])
			else:
				ok = Game.players().all(func(p): return Game.state(p).zones.bf.all(func(c): return c.u == r.born or not Game.is_creature(c) or Combat.pt(c).x < pw))
			r.did = ok
			if ok:
				r._send(f[0], {"act": "draw", "n": 1})
		"d_perm":
			pass
		"d_cmdin":
			var l: Array = Game.me.zones.cmd.map(func(c): return [Game.pid, c])
			for x in await r.cards("¿Qué comandante?", l):
				Game.move([x[1].u], "bf", {"put": true})
				r.last = [x]
		"d_opps":
			for p in r.t._opponents():
				if p != r.cause and r.tally > 0:
					r._send(p, {"act": "life", "n": -r.tally, "dmg": true})
		"d_onebott":
			var top: Array = r.last.filter(func(x): return x[0] == Game.pid)
			if top.is_empty():
				top = Game.me.zones.lib.slice(0, 3).map(func(c): return [Game.pid, c])
			for z in [["¿Cuál a la mano?", "hand"], ["¿Cuál al fondo?", "the bottom of your library"], ["", "ex"]]:
				var got: Array = await r.cards(z[0], top) if z[0] != "" else top
				if got.is_empty():
					continue
				if z[1] == "ex":
					Game.move([got[0][1].u], "ex")
				else:
					r._put([got[0][1].u], z[1])
				top = top.filter(func(x): return x[1].u != got[0][1].u)
		_:
			return false
	return true

## Paga eso o la sacrifica.
static func _or_sac(r, cost: String) -> void:
	var ok := false
	if cost != "":
		var say := cost.replace(" life", " vidas")
		if await r._pick_one("¿Pagas %s?" % say, [Lang.x("Pagar")], true, "No: se sacrifica") != "":
			ok = await r.pay(r.src, {"cost": "pay " + cost if cost.contains("life") else cost, "eff": ""})
	if not ok and r._me().size() > 0:
		Game.move(r._me(), "gy", {"sac": true})
