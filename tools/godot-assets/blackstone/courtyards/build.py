"""Final step of the Blackstone asset build. See README.md."""
import argparse
import forge
import formation
import aprons
from forge import Yard
from cut import openings, check_footings
import old_shop, dispatch, wheelhouse, loft, marina, hydrometry, timber, portal, quarry, east, paddock, aerodrome, erection, workshop, receiving, foley, casting

def build():
    yard=Yard()
    old_shop.build(yard)
    receiving.build(yard)
    casting.build(yard)
    workshop.build(yard)
    erection.build(yard)
    aerodrome.build(yard)
    paddock.build(yard)
    east.build(yard)
    quarry.build(yard)
    portal.build(yard)
    timber.build(yard)
    hydrometry.build(yard)
    marina.build(yard)
    loft.build(yard)
    wheelhouse.build(yard)
    dispatch.build(yard)
    aprons.build(yard)
    names=[p[0] for p in yard.data['paths']]
    if len(set(names))!=len(names) or any(len(p[2])<2 for p in yard.data['paths']):
        raise ValueError('Missing or duplicated route in the driving checks')
    formation.finish(yard)
    check_footings(yard.data)
    profile=yard.bake()
    openings(profile["cut"])
    foley.bank()

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--check',action='store_true',help='check for stale outputs without rewriting anything')
    forge.CHECK_ONLY=cli.parse_args().check
    build()
