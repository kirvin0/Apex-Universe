import { COMPONENT_CATEGORIES, componentOptions } from './engineering.js';

export function normalizeOwnedComponents(specOrId,raw) {
  return Object.fromEntries(COMPONENT_CATEGORIES.map(category=>{
    const max=Math.max(0,...componentOptions(specOrId,category.id).map(option=>option.tier));
    const value=raw?.[category.id];
    return [category.id,Number.isInteger(value)?Math.max(0,Math.min(max,value)):0];
  }));
}

/** Quotes and orders use one source of prices. Installation is a separate free setup operation. */
export function componentPurchaseStatus(profile,carId,category,tier) {
  if (!Number.isInteger(tier)||!COMPONENT_CATEGORIES.some(item=>item.id===category)) return null;
  const option=componentOptions(carId,category).find(item=>item.tier===tier);
  if (!option) return null;
  const ownedTier=normalizeOwnedComponents(carId,profile.upgrades?.[carId]?.components)[category];
  const owned=ownedTier>=tier,carOwned=profile.ownedCars?.includes(carId)===true;
  const missingCredits=Math.max(0,option.price-profile.credits);
  const needsPrevious=tier>ownedTier+1;
  return {...option,carId,category,ownedTier,owned,carOwned,missingCredits,needsPrevious,
    canBuy:carOwned&&tier>0&&!owned&&!needsPrevious&&missingCredits===0&&Number.isFinite(profile.credits)};
}

export function purchaseComponent(profile,carId,category,tier) {
  const quote=componentPurchaseStatus(profile,carId,category,tier);
  if (!quote?.canBuy) return false;
  profile.credits-=quote.price;
  profile.upgrades[carId].components=normalizeOwnedComponents(carId,profile.upgrades[carId].components);
  profile.upgrades[carId].components[category]=tier;
  return true;
}
