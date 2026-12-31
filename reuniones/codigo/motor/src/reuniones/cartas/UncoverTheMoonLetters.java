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

public final class UncoverTheMoonLetters extends CardImpl {

    public UncoverTheMoonLetters(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.ENCHANTMENT}, "{3}{U}");
        Ability ability = new SpellCastControllerTriggeredAbility(new UncoverTheMoonLettersEffect(), StaticFilters.FILTER_SPELL_A_NON_CREATURE, false, SetTargetPointer.SPELL);
        ability.addWatcher(new ManaPaidSourceWatcher());
        this.addAbility(ability);
    }

    private UncoverTheMoonLetters(final UncoverTheMoonLetters card) {
        super(card);
    }

    @Override
    public UncoverTheMoonLetters copy() {
        return new UncoverTheMoonLetters(this);
    }
}

class UncoverTheMoonLettersEffect extends OneShotEffect {
    UncoverTheMoonLettersEffect() {
        super(Outcome.DrawCard);
        staticText = "you may draw X cards, where X is the amount of mana spent to cast that spell. If you do, discard two cards";
    }

    private UncoverTheMoonLettersEffect(final UncoverTheMoonLettersEffect e) {
        super(e);
    }

    @Override
    public UncoverTheMoonLettersEffect copy() {
        return new UncoverTheMoonLettersEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        int x = ManaPaidSourceWatcher.getTotalPaid(getTargetPointer().getFirst(game, source), game);
        if (!player.chooseUse(Outcome.DrawCard, "Draw " + x + " cards, then discard two cards?", source, game)) {
            return false;
        }
        player.drawCards(x, source, game);
        player.discard(2, false, false, source, game);
        return true;
    }
}
