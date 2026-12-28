"""Final step of the Blackstone asset build. See README.md."""
from forge import Yard
from cut import openings
import old_shop, portal, quarry, east, paddock, aerodrome, erection, workshop, receiving, foley, casting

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
    profile=yard.bake()
    openings(profile["cut"])
    foley.bank()

if __name__=="__main__":
    build()
