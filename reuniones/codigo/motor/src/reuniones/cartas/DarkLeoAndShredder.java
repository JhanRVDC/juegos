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

public final class DarkLeoAndShredder extends CardImpl {
    private static final FilterCreaturePermanent filter = new FilterCreaturePermanent(SubType.NINJA, "Ninjas");

    static {
        filter.add(AttackingPredicate.instance);
    }

    public DarkLeoAndShredder(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{W}{B}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.MUTANT);
        this.subtype.add(SubType.NINJA);
        this.subtype.add(SubType.TURTLE);
        this.subtype.add(SubType.HUMAN);
        this.power = new MageInt(1);
        this.toughness = new MageInt(3);
        this.addAbility(new SneakAbility(this, "{W}{B}"));
        this.addAbility(new SimpleStaticAbility(new GainAbilityControlledEffect(
                DeathtouchAbility.getInstance(), Duration.WhileOnBattlefield, filter
        ).setText("attacking Ninjas you control have deathtouch")));
        this.addAbility(new DealsCombatDamageToAPlayerTriggeredAbility(new DarkLeoAndShredderEffect(), false, true));
    }

    private DarkLeoAndShredder(final DarkLeoAndShredder card) {
        super(card);
    }

    @Override
    public DarkLeoAndShredder copy() {
        return new DarkLeoAndShredder(this);
    }
}

class DarkLeoAndShredderEffect extends OneShotEffect {
    DarkLeoAndShredderEffect() {
        super(Outcome.Benefit);
        staticText = "create a 1/1 black Ninja creature token. Then if you control five or more Ninjas, that player loses half their life, rounded up";
    }

    private DarkLeoAndShredderEffect(final DarkLeoAndShredderEffect e) {
        super(e);
    }

    @Override
    public DarkLeoAndShredderEffect copy() {
        return new DarkLeoAndShredderEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        new Ninja11Token().putOntoBattlefield(1, game, source);
        game.processAction();
        if (game.getBattlefield().countAll(new FilterPermanent(SubType.NINJA, "Ninjas"), source.getControllerId(), game) >= 5) {
            Player rival = game.getPlayer(getTargetPointer().getFirst(game, source));
            if (rival != null && rival.getLife() > 0) {
                rival.loseLife((rival.getLife() + 1) / 2, game, source, false);
            }
        }
        return true;
    }
}
