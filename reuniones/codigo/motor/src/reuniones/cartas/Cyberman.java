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

/** Cartas boca abajo que son criaturas artefacto Cyberman 2/2. */
public class Cyberman extends ContinuousEffectImpl {

    public Cyberman() {
        super(Duration.Custom, Layer.CopyEffects_1, SubLayer.FaceDownEffects_1b, Outcome.BecomeCreature);
        staticText = "It's a 2/2 Cyberman artifact creature";
    }

    private Cyberman(final Cyberman e) {
        super(e);
    }

    @Override
    public Cyberman copy() {
        return new Cyberman(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Permanent t = game.getPermanent(getTargetPointer().getFirst(game, source));
        if (t == null || !t.isFaceDown(game)) {
            discard();
            return false;
        }
        t.setName(EmptyNames.FACE_DOWN_CREATURE.getObjectName());
        t.removeAllSuperTypes(game);
        t.removeAllCardTypes(game);
        t.removeAllSubTypes(game);
        t.getSubtype().clear();
        t.addCardType(game, CardType.ARTIFACT, CardType.CREATURE);
        t.getSubtype().add(SubType.CYBERMAN);
        t.addSubType(game, SubType.CYBERMAN);
        t.getColor(game).setColor(ObjectColor.COLORLESS);
        t.removeAllAbilities(source.getSourceId(), game);
        t.getPower().setModifiedBaseValue(2);
        t.getToughness().setModifiedBaseValue(2);
        return true;
    }

    public static boolean poner(Set<Card> cards, Player player, boolean tapped, Ability source, Game game) {
        if (cards.isEmpty()) {
            return false;
        }
        for (Card card : cards) {
            game.addEffect(new Cyberman().setTargetPointer(new FixedTarget(new MageObjectReference(card, game, 1))), source);
        }
        return player.moveCards(cards, Zone.BATTLEFIELD, source, game, tapped, true, false, null);
    }
}
