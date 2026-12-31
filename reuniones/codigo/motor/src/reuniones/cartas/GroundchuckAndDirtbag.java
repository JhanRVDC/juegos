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

public final class GroundchuckAndDirtbag extends CardImpl {
    private static final FilterControlledLandPermanent filter = new FilterControlledLandPermanent("you tap a land");

    public GroundchuckAndDirtbag(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{4}{G}{G}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.OX);
        this.subtype.add(SubType.MOLE);
        this.subtype.add(SubType.MUTANT);
        this.power = new MageInt(8);
        this.toughness = new MageInt(8);
        this.addAbility(TrampleAbility.getInstance());
        this.addAbility(new TapForManaAllTriggeredManaAbility(
                new BasicManaEffect(Mana.GreenMana(1)), filter, SetTargetPointer.NONE
        ));
    }

    private GroundchuckAndDirtbag(final GroundchuckAndDirtbag card) {
        super(card);
    }

    @Override
    public GroundchuckAndDirtbag copy() {
        return new GroundchuckAndDirtbag(this);
    }
}
