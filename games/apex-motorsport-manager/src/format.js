// Shared Russian count forms for career and presentation text.
export const countWord=(value,one,few,many)=>{const n=Math.abs(Math.trunc(value));return n%10===1&&n%100!==11?one:n%10>=2&&n%10<=4&&(n%100<12||n%100>14)?few:many;};
export const roundWord=n=>countWord(n,'этап','этапа','этапов');
export const lapWord=n=>countWord(n,'круг','круга','кругов');
export const yearWord=n=>countWord(n,'год','года','лет');
