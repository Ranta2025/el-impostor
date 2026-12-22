import { suspectMarkup, type Suspect } from './suspects';

export interface ResultImageData {
  headline: string;
  winners: Suspect[];
  wordLabel: string;
  /** Empty when the last round is unknown, e.g. after a reconnection. */
  word: string;
  liars: string;
}

const WIDTH = 1080;
const HEIGHT = 1350;

function loadImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error('image'));
    image.src = src;
  });
}

function wrap(context: CanvasRenderingContext2D, text: string, maxWidth: number): string[] {
  const lines: string[] = [];
  let line = '';
  for (const word of text.split(' ')) {
    const next = line === '' ? word : `${line} ${word}`;
    if (line !== '' && context.measureText(next).width > maxWidth) {
      lines.push(line);
      line = word;
    } else {
      line = next;
    }
  }
  if (line !== '') lines.push(line);
  return lines;
}

/** Draws the final result on this device with the active theme. Nothing is uploaded. */
export async function renderResultImage(data: ResultImageData): Promise<Blob> {
  const canvas = document.createElement('canvas');
  canvas.width = WIDTH;
  canvas.height = HEIGHT;
  const context = canvas.getContext('2d');
  if (context === null) throw new Error('canvas');
  const styles = getComputedStyle(document.documentElement);
  const color = (name: string): string => styles.getPropertyValue(name).trim();

  context.fillStyle = color('--accent');
  context.fillRect(0, 0, WIDTH, HEIGHT);
  context.textAlign = 'center';
  context.fillStyle = color('--on-accent');

  /** Returns the baseline that follows the drawn text. */
  const write = (text: string, y: number, size: number, black = true): number => {
    context.font = `${black ? '400' : '700'} ${size}px ${black ? "'Archivo Black'" : 'Archivo'}, sans-serif`;
    let baseline = y;
    for (const line of wrap(context, text, WIDTH - 180)) {
      context.fillText(line, WIDTH / 2, baseline, WIDTH - 180);
      baseline += size * 1.15;
    }
    return baseline;
  };

  const afterHeadline = write(data.headline, 150, 76);

  const shown = data.winners.slice(0, 4);
  const size = shown.length > 1 ? Math.floor(900 / shown.length) : 440;
  const images = await Promise.all(
    shown.map((suspect, index) =>
      loadImage(
        `data:image/svg+xml;charset=utf-8,${encodeURIComponent(
          `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}">${suspectMarkup(suspect, 'happy', `s${index}`)}</svg>`,
        )}`,
      ),
    ),
  );
  const top = Math.min(afterHeadline, 420);
  images.forEach((image, index) => {
    context.drawImage(image, (WIDTH - size * images.length) / 2 + size * index, top, size, size);
  });

  if (data.word !== '') {
    context.fillStyle = color('--on-accent');
    context.fillRect(70, 850, WIDTH - 140, 370);
    context.fillStyle = color('--accent');
    write(data.wordLabel, 925, 38, false);
    const afterWord = write(data.word, 1010, data.word.length > 40 ? 44 : 70);
    write(data.liars, Math.min(afterWord + 20, 1180), 38, false);
  }

  context.fillStyle = color('--on-accent');
  write('importor.vercel.app', 1300, 44, false);

  return new Promise((resolve, reject) => {
    canvas.toBlob((blob) => (blob === null ? reject(new Error('blob')) : resolve(blob)), 'image/png');
  });
}
