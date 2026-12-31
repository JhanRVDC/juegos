package reuniones.cartas;

import java.util.*;
import java.util.stream.Collectors;
import mage.MageInt;
import mage.MageObject;
import mage.MageObjectReference;
import mage.ObjectColor;
import mage.Mana;
import mage.abilities.Ability;
import mage.abilities.TriggeredAbilityImpl;
import mage.abilities.common.*;
import mage.abilities.condition.common.*;
import mage.abilities.costs.common.*;
import mage.abilities.costs.mana.*;
import mage.abilities.dynamicvalue.common.*;
import mage.abilities.effects.*;
import mage.abilities.effects.common.*;
import mage.abilities.effects.common.combat.*;
import mage.abilities.effects.common.continuous.*;
import mage.abilities.effects.common.counter.*;
import mage.abilities.effects.mana.*;
import mage.abilities.keyword.*;
import mage.abilities.effects.common.discard.DiscardEachPlayerEffect;
import mage.abilities.triggers.BeginningOfEndStepTriggeredAbility;
import mage.cards.*;
import mage.choices.*;
import mage.constants.*;
import mage.counters.*;
import mage.filter.*;
import mage.filter.common.*;
import mage.filter.predicate.*;
import mage.filter.predicate.mageobject.*;
import mage.filter.predicate.permanent.*;
import mage.game.*;
import mage.game.events.*;
import mage.game.permanent.*;
import mage.game.permanent.token.*;
import mage.game.stack.*;
import mage.players.*;
import mage.target.*;
import mage.target.common.*;
import mage.target.targetpointer.*;
import mage.util.*;
import mage.util.functions.*;
import mage.watchers.common.*;

public final class Missy extends CardImpl {
    private static final FilterCreaturePermanent filter = new FilterCreaturePermanent("another nonartifact creature");

    static {
        filter.add(AnotherPredicate.instance);
        filter.add(Predicates.not(CardType.ARTIFACT.getPredicate()));
    }

    public Missy(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{3}{U}{B}{R}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.TIME_LORD);
        this.subtype.add(SubType.ROGUE);
        this.power = new MageInt(4);
        this.toughness = new MageInt(5);
        this.addAbility(new DiesCreatureTriggeredAbility(new MissyEffect(), false, filter, true));
        this.addAbility(new BeginningOfEndStepTriggeredAbility(new FaceVillainousChoiceOpponentsEffect(
                new FaceVillainousChoice(Outcome.Damage, new MissyDamage(), new MissyDraw())
        )));
    }

    private Missy(final Missy card) {
        super(card);
    }

    @Override
    public Missy copy() {
        return new Missy(this);
    }
}

class MissyEffect extends OneShotEffect {
    MissyEffect() {
        super(Outcome.PutCreatureInPlay);
        staticText = "return it to the battlefield under your control face down and tapped. It's a 2/2 Cyberman artifact creature";
    }

    private MissyEffect(final MissyEffect e) {
        super(e);
    }

    @Override
    public MissyEffect copy() {
        return new MissyEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        Set<Card> cards = new CardsImpl(getTargetPointer().getTargets(game, source)).getCards(game);
        return Cyberman.poner(cards, player, true, source, game);
    }
}

class MissyDamage extends VillainousChoice {
    MissyDamage() {
        super("Each artifact creature you control deals 1 damage to that opponent", "Each artifact creature {controller} controls deals 1 damage to you");
    }

    @Override
    public boolean doChoice(Player player, Game game, Ability source) {
        for (Permanent p : game.getBattlefield().getAllActivePermanents(StaticFilters.FILTER_PERMANENT_ARTIFACT_CREATURE, source.getControllerId(), game)) {
            player.damage(1, p.getId(), source, game);
        }
        return true;
    }
}

class MissyDraw extends VillainousChoice {
    MissyDraw() {
        super("you draw a card and chaos ensues", "{controller} draws a card and chaos ensues");
    }

    @Override
    public boolean doChoice(Player player, Game game, Ability source) {
        Player me = game.getPlayer(source.getControllerId());
        return me != null && me.drawCards(1, source, game) > 0;
    }
}
