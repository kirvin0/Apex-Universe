/** Display preference is device-local and deliberately independent of career saves. */
export const THEME_STORAGE_KEY='apex-motorsport-manager.theme.v1';
export const THEME_PREFERENCES=Object.freeze(['system','light','dark']);
export const normalizeThemePreference=value=>THEME_PREFERENCES.includes(value)?value:'system';
export const resolveTheme=(preference,prefersDark=false)=>{
 const choice=normalizeThemePreference(preference);
 return choice==='system'?(prefersDark?'dark':'light'):choice;
};

/** The environment argument keeps resolution and storage failure behavior testable. */
export function createThemeController(environment=globalThis){
 let preference='system',media;
 try{preference=normalizeThemePreference(environment.localStorage?.getItem(THEME_STORAGE_KEY));}catch{}
 try{media=environment.matchMedia?.('(prefers-color-scheme: dark)');}catch{}
 const getThemePreference=()=>preference;
 const applyTheme=()=>{
  const actual=resolveTheme(preference,!!media?.matches),document=environment.document,root=document?.documentElement;
  if(root){
   root.dataset.theme=actual;
   root.dataset.themePreference=preference;
   if(root.style)root.style.colorScheme=actual;
  }
  document?.querySelector?.('meta[name="theme-color"]')?.setAttribute?.('content',actual==='dark'?'#20221f':'#eeefeb');
  return actual;
 };
 const setThemePreference=value=>{
  if(!THEME_PREFERENCES.includes(value))throw new TypeError('Theme must be system, light or dark');
  preference=value;
  try{environment.localStorage?.setItem(THEME_STORAGE_KEY,preference);}catch{}
  return applyTheme();
 };
 const themeButtonLabel=()=>({'system':'Тема: системная','light':'Тема: светлая','dark':'Тема: тёмная'}[preference]);
 const onSystemChange=()=>{if(preference==='system')applyTheme();};
 const onStorage=event=>{
  if(event.key!==THEME_STORAGE_KEY&&event.key!==null)return;
  preference=normalizeThemePreference(event.newValue);applyTheme();
 };
 if(media?.addEventListener)media.addEventListener('change',onSystemChange);
 else media?.addListener?.(onSystemChange);
 environment.addEventListener?.('storage',onStorage);
 const dispose=()=>{
  if(media?.removeEventListener)media.removeEventListener('change',onSystemChange);
  else media?.removeListener?.(onSystemChange);
  environment.removeEventListener?.('storage',onStorage);
 };
 return {getThemePreference,setThemePreference,applyTheme,themeButtonLabel,dispose};
}

const controller=createThemeController();
export const {getThemePreference,setThemePreference,applyTheme,themeButtonLabel}=controller;
applyTheme();
