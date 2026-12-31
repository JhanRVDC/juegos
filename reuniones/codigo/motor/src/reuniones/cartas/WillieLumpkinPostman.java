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

public final class WillieLumpkinPostman extends CardImpl {

    public WillieLumpkinPostman(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{W}{U}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.HUMAN);
        this.subtype.add(SubType.CITIZEN);
        this.power = new MageInt(1);
        this.toughness = new MageInt(3);
        this.addAbility(new CantBeBlockedSourceAbility());
        this.addAbility(new DealsCombatDamageToAPlayerTriggeredAbility(new WillieLumpkinEffect(), false, true));
    }

    private WillieLumpkinPostman(final WillieLumpkinPostman card) {
        super(card);
    }

    @Override
    public WillieLumpkinPostman copy() {
        return new WillieLumpkinPostman(this);
    }
}

class WillieLumpkinEffect extends OneShotEffect {
    WillieLumpkinEffect() {
        super(Outcome.DrawCard);
        staticText = "you draw a card and that player may draw a card. If they do, that player can't attack you or permanents you control during their next turn";
    }

    private WillieLumpkinEffect(final WillieLumpkinEffect e) {
        super(e);
    }

    @Override
    public WillieLumpkinEffect copy() {
        return new WillieLumpkinEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        player.drawCards(1, source, game);
        Player rival = game.getPlayer(getTargetPointer().getFirst(game, source));
        if (rival != null && rival.chooseUse(Outcome.DrawCard, "Draw a card? If you do, you can't attack " + player.getName() + " during your next turn", source, game)
                && rival.drawCards(1, source, game) > 0) {
            game.addEffect(new WillieLumpkinRestriction(rival.getId(), game.getTurnNum()), source);
        }
        return true;
    }
}

class WillieLumpkinRestriction extends RestrictionEffect {
    private final UUID who;
    private final int since;

    WillieLumpkinRestriction(UUID who, int since) {
        super(Duration.Custom);
        this.who = who;
        this.since = since;
        staticText = "that player can't attack you or permanents you control during their next turn";
    }

    private WillieLumpkinRestriction(final WillieLumpkinRestriction e) {
        super(e);
        this.who = e.who;
        this.since = e.since;
    }

    @Override
    public WillieLumpkinRestriction copy() {
        return new WillieLumpkinRestriction(this);
    }

    @Override
    public boolean isInactive(Ability source, Game game) {
        // se acaba al terminar el primer turno suyo que venga despues
        return game.getTurnNum() > since && game.isActivePlayer(who) && game.getTurnStepType() == PhaseStep.CLEANUP;
    }

    @Override
    public boolean applies(Permanent permanent, Ability source, Game game) {
        return permanent.isControlledBy(who) && game.getTurnNum() > since && game.isActivePlayer(who);
    }

    @Override
    public boolean canAttack(Permanent attacker, UUID defenderId, Ability source, Game game, boolean canUseChooseDialogs) {
        if (defenderId == null) {
            return true;
        }
        Permanent p = game.getPermanent(defenderId);
        return p == null ? !defenderId.equals(source.getControllerId()) : !p.isControlledBy(source.getControllerId());
    }
}
