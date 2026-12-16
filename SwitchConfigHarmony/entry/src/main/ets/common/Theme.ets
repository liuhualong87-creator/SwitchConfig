export class Palette {
  static readonly bg: string = '#08101D';
  static readonly bgDeep: string = '#050B14';
  static readonly card: string = '#101B2D';
  static readonly cardAlt: string = '#0C1626';
  static readonly border: string = '#1D2E45';
  static readonly borderStrong: string = '#2A425F';
  static readonly text: string = '#E8F1FB';
  static readonly textSub: string = '#93A7BF';
  static readonly textFaint: string = '#5F7691';
  static readonly accent: string = '#2DD4BF';
  static readonly accentDeep: string = '#0F766E';
  static readonly cyan: string = '#38BDF8';
  static readonly blue: string = '#3B82F6';
  static readonly warn: string = '#FBBF24';
  static readonly danger: string = '#F87171';
  static readonly ok: string = '#34D399';
  static readonly purple: string = '#A78BFA';
  static readonly overlay: string = '#CC02060C';
  static readonly terminalBg: string = '#04090F';
}

export class TextSize {
  static readonly hero: number = 30;
  static readonly title: number = 22;
  static readonly section: number = 17;
  static readonly body: number = 15;
  static readonly small: number = 13;
  static readonly tiny: number = 11;
}

export class Radius {
  static readonly card: number = 18;
  static readonly control: number = 12;
  static readonly pill: number = 999;
}

export function tint(color: string, alphaHex: string): string {
  if (color.length === 7 && color.charAt(0) === '#') {
    return '#' + alphaHex + color.substring(1);
  }
  return color;
}

export function shortTime(iso: string): string {
  if (iso.length >= 16) {
    return iso.substring(0, 16).replace('T', ' ');
  }
  return iso;
}

export function nowIso(): string {
  return new Date().toISOString();
}
