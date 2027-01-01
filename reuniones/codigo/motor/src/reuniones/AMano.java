package reuniones;

import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import mage.MageInt;
import mage.Mana;
import mage.ObjectColor;
import mage.abilities.Ability;
import mage.abilities.common.SimpleStaticAbility;
import mage.abilities.effects.ContinuousEffect;
import mage.abilities.effects.common.CreateTokenCopyTargetEffect;
import mage.abilities.effects.common.InfoEffect;
import mage.abilities.effects.common.continuous.*;
import mage.abilities.keyword.*;
import mage.cards.*;
import mage.cards.repository.*;
import mage.constants.*;
import mage.counters.*;
import mage.filter.FilterCard;
import mage.game.Game;
import mage.game.permanent.Permanent;
import mage.game.permanent.token.Token;
import mage.game.permanent.token.TokenImpl;
import mage.players.Player;
import mage.server.game.GameController;
import mage.target.common.TargetCardInLibrary;
import mage.target.targetpointer.FixedTarget;
import mage.target.targetpointer.FixedTargets;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.*;
import java.util.stream.Collectors;

/** Lo que en una mesa de verdad se hace con la mano: mover cartas, contadores, vidas, fichas... Todo queda en el registro. */
public final class AMano {
    private static final int MAX = 60;
    private static final Map<String, Zone> ZONAS = new HashMap<>();
    private static final Map<String, String> NOMBRES = new HashMap<>();
    private static final Map<String, Ability> HABILIDADES = new HashMap<>();

    static {
        ZONAS.put("mano", Zone.HAND);
        ZONAS.put("mesa", Zone.BATTLEFIELD);
        ZONAS.put("cementerio", Zone.GRAVEYARD);
        ZONAS.put("exilio", Zone.EXILED);
        ZONAS.put("mando", Zone.COMMAND);
        ZONAS.put("arriba", Zone.LIBRARY);
        ZONAS.put("fondo", Zone.LIBRARY);
        NOMBRES.put("mano", "la mano");
        NOMBRES.put("mesa", "la mesa");
        NOMBRES.put("cementerio", "el cementerio");
        NOMBRES.put("exilio", "el exilio");
        NOMBRES.put("mando", "la zona de mando");
        NOMBRES.put("arriba", "lo alto de la biblioteca");
        NOMBRES.put("fondo", "el fondo de la biblioteca");
        HABILIDADES.put("flying", FlyingAbility.getInstance());
        HABILIDADES.put("haste", HasteAbility.getInstance());
        HABILIDADES.put("trample", TrampleAbility.getInstance());
        HABILIDADES.put("vigilance", VigilanceAbility.getInstance());
        HABILIDADES.put("lifelink", LifelinkAbility.getInstance());
        HABILIDADES.put("deathtouch", DeathtouchAbility.getInstance());
        HABILIDADES.put("first strike", FirstStrikeAbility.getInstance());
        HABILIDADES.put("double strike", DoubleStrikeAbility.getInstance());
        HABILIDADES.put("menace", new MenaceAbility());
        HABILIDADES.put("reach", ReachAbility.getInstance());
        HABILIDADES.put("hexproof", HexproofAbility.getInstance());
        HABILIDADES.put("indestructible", IndestructibleAbility.getInstance());
        HABILIDADES.put("shroud", ShroudAbility.getInstance());
        HABILIDADES.put("defender", DefenderAbility.getInstance());
        HABILIDADES.put("infect", InfectAbility.getInstance());
        HABILIDADES.put("flash", FlashAbility.getInstance());
    }

    private AMano() {
    }

    /** Apunta la orden para que la haga el hilo de la partida. Devuelve null, o por que no se puede. */
    public static String pide(GameController controller, UUID userId, String json) {
        try {
            Field f = GameController.class.getDeclaredField("game");
            f.setAccessible(true);
            Game game = (Game) f.get(controller);
            Method q = GameController.class.getDeclaredMethod("getPlayerId", UUID.class);
            q.setAccessible(true);
            UUID me = (UUID) q.invoke(controller, userId);
            Player player = me == null ? null : game.getPlayer(me);
            if (player == null || !player.isInGame() || game.hasEnded()) {
                return "No estas jugando esta partida.";
            }
            JsonObject o = new JsonParser().parse(json).getAsJsonObject();
            String op = txt(o, "op", "");
            if (op.equals("marca") || op.equals("atras") || op.equals("turno")) {
                return Atras.pide(game, player, op, num(o, "n", 0));
            }
            // la hace quien este contestando ahora: si no, habria que esperar a que me toque a mi
            Player who = game.getPlayers().values().stream()
                    .filter(p -> p.isHuman() && p.isInGame() && p.isWaitingForPriority()).findFirst().orElse(player);
            who.queueGameThreadAction(g -> {
                try {
                    haz(g, me, o);
                    g.applyEffects();
                } catch (Exception e) {
                    e.printStackTrace();
                    g.informPlayers("A mano: no se ha podido (" + e + ")");
                }
            });
            return null;
        } catch (Exception e) {
            return String.valueOf(e);
        }
    }

    private static String txt(JsonObject o, String k, String no) {
        return o.has(k) && !o.get(k).isJsonNull() ? o.get(k).getAsString() : no;
    }

    private static int num(JsonObject o, String k, int no) {
        return o.has(k) && !o.get(k).isJsonNull() ? o.get(k).getAsInt() : no;
    }

    private static boolean si(JsonObject o, String k) {
        return o.has(k) && o.get(k).getAsBoolean();
    }

    private static List<String> lista(JsonObject o, String k) {
        List<String> l = new ArrayList<>();
        if (o.has(k) && o.get(k).isJsonArray()) {
            for (JsonElement e : o.getAsJsonArray(k)) {
                if (l.size() < MAX) {
                    l.add(e.getAsString());
                }
            }
        }
        return l;
    }

    private static Ability fuente(UUID me) {
        Ability a = new SimpleStaticAbility(Zone.OUTSIDE, new InfoEffect("a mano"));
        a.setControllerId(me);
        return a;
    }

    private static void di(Game game, UUID me, String t) {
        game.informPlayers("A mano: " + game.getPlayer(me).getLogName() + " " + t);
    }

    private static void haz(Game game, UUID me, JsonObject o) {
        Ability src = fuente(me);
        Player yo = game.getPlayer(me);
        List<UUID> ids = lista(o, "ids").stream().map(UUID::fromString).collect(Collectors.toList());
        Player quien = o.has("quien") ? game.getPlayer(UUID.fromString(txt(o, "quien", ""))) : yo;
        if (quien == null) {
            return;
        }
        int n = Math.max(-9999, Math.min(9999, num(o, "n", 1)));
        List<Permanent> perms = ids.stream().map(game::getPermanent).filter(Objects::nonNull).collect(Collectors.toList());
        String names = nombres(game, ids);
        Duration dura = si(o, "siempre") ? Duration.Custom : Duration.EndOfTurn;
        String hasta = si(o, "siempre") ? "" : " hasta final de turno";
        switch (txt(o, "op", "")) {
            case "mover":
                mover(game, yo, src, ids, txt(o, "zona", ""), quien, si(o, "girada"), si(o, "abajo"));
                break;
            case "vida":
                if (si(o, "poner")) {
                    di(game, me, "pone las vidas de " + quien.getLogName() + " en " + n);
                    quien.setLife(n, game, src);
                } else if (n >= 0) {
                    di(game, me, "da " + n + " vidas a " + quien.getLogName());
                    quien.gainLife(n, game, src);
                } else {
                    di(game, me, "quita " + -n + " vidas a " + quien.getLogName());
                    quien.loseLife(-n, game, src, false);
                }
                break;
            case "contador": {
                String tipo = txt(o, "tipo", "+1/+1").trim().toLowerCase(Locale.ENGLISH);
                di(game, me, (n >= 0 ? "pone " : "quita ") + Math.abs(n) + " de " + tipo + (ids.isEmpty() ? " a " + quien.getLogName() : " en " + names));
                if (ids.isEmpty()) {
                    if (n >= 0) {
                        quien.addCounters(contador(tipo, n), me, src, game);
                    } else {
                        quien.loseCounters(tipo, -n, src, game);
                    }
                }
                for (UUID id : ids) {
                    Card c = game.getPermanent(id) != null ? game.getPermanent(id) : game.getCard(id);
                    if (c != null && n >= 0) {
                        c.addCounters(contador(tipo, n), me, src, game);
                    } else if (c != null) {
                        c.removeCounters(tipo, -n, src, game);
                    }
                }
                break;
            }
            case "fuerza": {
                int p = num(o, "p", 0);
                int t = num(o, "t", 0);
                boolean base = si(o, "base");
                di(game, me, base ? "deja " + names + " en " + p + "/" + t + hasta : "da " + signo(p) + "/" + signo(t) + " a " + names + hasta);
                for (Permanent q : perms) {
                    pon(game, src, base ? new SetBasePowerToughnessTargetEffect(p, t, dura) : new BoostTargetEffect(p, t, dura), q);
                }
                break;
            }
            case "habilidad":
                for (String k : lista(o, "cuales")) {
                    Ability a = HABILIDADES.get(k);
                    if (a != null) {
                        di(game, me, "da " + k + " a " + names + hasta);
                        for (Permanent q : perms) {
                            pon(game, src, new GainAbilityTargetEffect(a.copy(), dura), q);
                        }
                    }
                }
                break;
            case "girar":
                di(game, me, (si(o, "poner") ? "gira " : "endereza ") + names);
                for (Permanent q : perms) {
                    if (si(o, "poner")) {
                        q.tap(src, game);
                    } else {
                        q.untap(game);
                    }
                }
                break;
            case "control":
                di(game, me, "da el control de " + names + " a " + quien.getLogName());
                for (Permanent q : perms) {
                    pon(game, src, new GainControlTargetEffect(Duration.Custom, true, quien.getId()), q);
                }
                break;
            case "copia":
                di(game, me, "crea " + Math.min(n, MAX) + " copia" + (n == 1 ? "" : "s") + " de " + names);
                for (Permanent q : perms) {
                    new CreateTokenCopyTargetEffect(quien.getId(), null, false, Math.max(1, Math.min(n, MAX)), si(o, "girada"), false)
                            .setTargetPointer(new FixedTarget(q, game)).apply(game, src);
                }
                break;
            case "ficha": {
                Token k = ficha(o);
                n = Math.max(1, Math.min(n, MAX));
                di(game, me, "crea " + (n == 1 ? "una ficha" : n + " fichas") + " de " + txt(o, "nombre", "?") + (quien == yo ? "" : " para " + quien.getLogName()));
                k.putOntoBattlefield(n, game, src, quien.getId(), si(o, "girada"), false);
                break;
            }
            case "robar":
                n = Math.max(1, Math.min(n, MAX));
                di(game, me, "hace robar " + n + " a " + quien.getLogName());
                quien.drawCards(n, src, game);
                break;
            case "moler":
                n = Math.max(1, Math.min(n, MAX));
                di(game, me, "manda " + n + " de la biblioteca de " + quien.getLogName() + " al cementerio");
                quien.millCards(n, src, game);
                break;
            case "barajar":
                di(game, me, "baraja su biblioteca");
                yo.shuffleLibrary(src, game);
                break;
            case "buscar": {
                di(game, me, "busca en su biblioteca");
                TargetCardInLibrary target = new TargetCardInLibrary(0, Math.max(1, Math.min(n, MAX)), new FilterCard("cards"));
                if (yo.searchLibrary(target, src, game) && !target.getTargets().isEmpty()) {
                    mover(game, yo, src, target.getTargets(), txt(o, "zona", "mano"), yo, si(o, "girada"), false);
                }
                yo.shuffleLibrary(src, game);
                break;
            }
            case "mana": {
                Mana m = new Mana();
                for (String k : lista(o, "colores")) {
                    switch (k) {
                        case "W": m.increaseWhite(); break;
                        case "U": m.increaseBlue(); break;
                        case "B": m.increaseBlack(); break;
                        case "R": m.increaseRed(); break;
                        case "G": m.increaseGreen(); break;
                        default: m.increaseColorless();
                    }
                }
                di(game, me, "se pone " + m + " de mana");
                yo.getManaPool().addMana(m, game, src);
                break;
            }
            default:
                break;
        }
    }

    private static String signo(int n) {
        return (n >= 0 ? "+" : "") + n;
    }

    private static Counter contador(String tipo, int n) {
        CounterType t = CounterType.findByName(tipo);
        return t == null ? new Counter(tipo, n) : t.createInstance(n);
    }

    private static void pon(Game game, Ability src, ContinuousEffect e, Permanent q) {
        e.setTargetPointer(new FixedTarget(q, game));
        game.addEffect(e, src);
    }

    private static String nombres(Game game, List<UUID> ids) {
        Map<String, Integer> l = new LinkedHashMap<>();
        for (UUID id : ids) {
            Permanent p = game.getPermanent(id);
            Card c = p != null ? p : game.getCard(id);
            if (c == null) {
                continue;
            }
            Zone z = game.getState().getZone(id);
            // lo que nadie ve, no se cuenta
            boolean oculta = p != null ? p.isFaceDown(game) : z == Zone.HAND || z == Zone.LIBRARY || c.isFaceDown(game);
            l.merge(oculta ? "una carta" : c.getLogName(), 1, Integer::sum);
        }
        return l.entrySet().stream().map(e -> e.getKey().equals("una carta") && e.getValue() > 1 ? e.getValue() + " cartas"
                : e.getKey() + (e.getValue() > 1 ? " x" + e.getValue() : "")).collect(Collectors.joining(", "));
    }

    private static void mover(Game game, Player yo, Ability src, List<UUID> ids, String zona, Player quien, boolean girada, boolean abajo) {
        Zone z = ZONAS.get(zona);
        if (z == null || ids.isEmpty()) {
            return;
        }
        Set<Card> cards = new LinkedHashSet<>();
        for (UUID id : ids) {
            Permanent p = game.getPermanent(id);
            Card c = p != null ? p : game.getCard(id);
            if (c != null && game.getState().getZone(id) != z || c != null && z == Zone.LIBRARY) {
                cards.add(c);
            }
        }
        if (cards.isEmpty()) {
            return;
        }
        di(game, yo.getId(), "mueve " + nombres(game, ids) + " a " + NOMBRES.get(zona)
                + (z == Zone.BATTLEFIELD && quien != yo ? " de " + quien.getLogName() : "") + (girada ? ", girada" : "") + (abajo ? ", boca abajo" : ""));
        switch (z) {
            case BATTLEFIELD:
                quien.moveCards(cards, z, src, game, girada, abajo, false, null);
                break;
            case LIBRARY: {
                Cards l = new CardsImpl();
                cards.forEach(c -> l.add(c.getId()));
                if (zona.equals("arriba")) {
                    yo.putCardsOnTopOfLibrary(l, game, src, false);
                } else {
                    yo.putCardsOnBottomOfLibrary(l, game, src, false);
                }
                break;
            }
            default:
                yo.moveCards(cards, z, src, game);
        }
    }

    /** La ficha de XMage que coincida, con sus habilidades; si no hay, una hecha a medida. */
    private static Token ficha(JsonObject o) {
        String name = txt(o, "nombre", "Ficha");
        int p = num(o, "p", 0);
        int t = num(o, "t", 0);
        List<String> colores = lista(o, "colores");
        ObjectColor color = new ObjectColor(String.join("", colores));
        List<String> keys = lista(o, "cuales");
        if (!si(o, "inventada")) {
            Token best = null;
            for (TokenInfo i : TokenRepository.instance.getByType(TokenType.TOKEN)) {
                if (!i.getName().equalsIgnoreCase(name) || i.getFullClassFileName() == null || i.getFullClassFileName().isEmpty()) {
                    continue;
                }
                try {
                    Token k = (Token) Class.forName(i.getFullClassFileName()).getConstructor().newInstance();
                    boolean texto = si(o, "texto");
                    if (k.getPower().getValue() == p && k.getToughness().getValue() == t && k.getColor(null).equals(color)
                            && (k.getAbilities().isEmpty() != texto)) {
                        // la que tenga justo esas palabras clave
                        boolean igual = keys.stream().allMatch(q -> k.getAbilities().getRules().toString().toLowerCase(Locale.ENGLISH).contains(q));
                        if (igual) {
                            return k;
                        }
                        best = best == null ? k : best;
                    }
                } catch (Exception | LinkageError e) {
                    // esa no se puede hacer suelta
                }
            }
            if (best != null) {
                return best;
            }
        }
        return new Ficha(name, p, t, color, lista(o, "tipos"), lista(o, "subtipos"), keys);
    }

    /** Una ficha a medida. */
    public static final class Ficha extends TokenImpl {
        Ficha(String name, int p, int t, ObjectColor color, List<String> types, List<String> subs, List<String> keys) {
            super(name.endsWith(" Token") ? name : name + " Token", name);
            this.color.setColor(color);
            for (String k : types) {
                try {
                    addCardType(CardType.valueOf(k.toUpperCase(Locale.ENGLISH)));
                } catch (IllegalArgumentException e) {
                    // tipo que no existe
                }
            }
            for (String k : subs) {
                SubType s = SubType.byDescription(k);
                if (s != null) {
                    addSubType(s);
                }
            }
            power = new MageInt(p);
            toughness = new MageInt(t);
            for (String k : keys) {
                if (HABILIDADES.containsKey(k)) {
                    addAbility(HABILIDADES.get(k).copy());
                }
            }
        }

        private Ficha(final Ficha f) {
            super(f);
        }

        @Override
        public Ficha copy() {
            return new Ficha(this);
        }
    }
}
