// Clean Arabic/English mixing in text the bot writes (owner, 21 Nov 2026: "English phrases LTR 100%, Arabic RTL 100%").
// Unicode isolates keep each phrase in its own direction wherever the text is shown (Chatwoot web and app, e-mail,
// WhatsApp), even when the screen itself is left-to-right.
const RLM = '‏';
const LRI = '⁦';
const RLI = '⁧';
const PDI = '⁩';
const ARABIC = /[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]/;

export function hasArabic(text: string): boolean {
  return ARABIC.test(text);
}

/** An English/number phrase inside Arabic text, kept left-to-right. */
export function ltr(text: string): string {
  return `${LRI}${text}${PDI}`;
}

/** An Arabic phrase inside English text, kept right-to-left. */
export function rtl(text: string): string {
  return `${RLI}${text}${PDI}`;
}

/** Latin words, codes and numbers with Latin letters (T-0012, HRA-20431, Chatwoot, info@x.com) isolated as LTR.
 *  Sentence punctuation right after a run (`HRA-20431.`, `Booking.com-470729:`) stays outside the isolate, so it
 *  belongs to the Arabic sentence and is drawn at its end, not between the Arabic word and the code. */
export function isolateLatin(text: string): string {
  return text.replace(/[A-Za-z0-9][A-Za-z0-9@._\-/:+#]*(?:\s+[A-Za-z0-9][A-Za-z0-9@._\-/:+#]*)*/g, (run) => {
    if (!/[A-Za-z]/.test(run)) return run;
    const core = run.replace(/[.:,\/-]+$/, '');
    return ltr(core) + run.slice(core.length);
  });
}

/** One line of free text: Arabic lines become a right-to-left paragraph with English phrases isolated inside;
 *  lines without Arabic are left as they are (left-to-right).
 *  A whole-line bold (`**…**`) keeps its `**` outside the isolate: inside it, a line ending in `)**` followed by
 *  PDI is not right-flanking and Chatwoot's markdown (marked, breaks+gfm) would not close the bold. */
export function bidiLine(line: string): string {
  if (!hasArabic(line)) return line;
  const bold = /^\*\*(?!\s)(.*\S)\*\*$/.exec(line);
  if (bold && !bold[1].includes('**')) return `${RLM}**${RLI}${isolateLatin(bold[1])}${PDI}**`;
  return `${RLM}${RLI}${isolateLatin(line)}${PDI}`;
}

export function bidiText(text: string): string {
  return text.split('\n').map(bidiLine).join('\n');
}
