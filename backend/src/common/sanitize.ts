/**
 * Anti-contournement : retire d'un texte libre (description d'offre) tout ce
 * qui permettrait de se contacter hors de la plateforme.
 */
const PHONE = /(\+?\s*237)?[\s.\-()]*[26](?:[\s.\-()]*\d){8}/g;
const EMAIL = /[\w.+-]+@[\w-]+(\.[\w-]+)+/g;
const URL = /\b(?:https?:\/\/|www\.)\S+/gi;
const HANDLES = /\b(whats\s?app|wa\.me|telegram|facebook|messenger|appel+e[\s-]?moi|mon\s+num[ée]ro|contacte[\s-]?moi)\b/gi;

export function maskContacts(text: string): { text: string; masked: boolean } {
  let masked = false;
  const replace = (re: RegExp, by: string) => (s: string) =>
    s.replace(re, () => {
      masked = true;
      return by;
    });
  let out = text;
  out = replace(URL, '[lien retiré]')(out);
  out = replace(EMAIL, '[contact retiré]')(out);
  out = replace(PHONE, '[numéro retiré]')(out);
  out = replace(HANDLES, '[contact retiré]')(out);
  return { text: out.trim(), masked };
}
