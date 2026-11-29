import sharp from 'sharp';
import { mkdir } from 'node:fs/promises';

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
  <rect width="1200" height="630" fill="#F7F1E6"/>
  <circle cx="1040" cy="90" r="260" fill="#D7E6DD"/>
  <rect x="0" y="522" width="1200" height="108" fill="#1B1F1D"/>
  <g transform="translate(64 56)">
    <rect width="52" height="52" rx="14" fill="#2F5D50"/>
    <path d="M12 17c4.7-2.1 9.4-1.8 13.5 1.4v21c-4.1-2.7-8.8-3-13.5-1.2V17Z" fill="#F7F1E6"/>
    <path d="M40 17c-4.7-2.1-9.4-1.8-13.5 1.4v21c4.1-2.7 8.8-3 13.5-1.2V17Z" fill="#FFFCF5"/>
    <path d="M34 12h4.2v14l-2.1-1.8-2.1 1.8V12Z" fill="#E4A23C"/>
    <text x="66" y="36" font-family="Segoe UI, Roboto, sans-serif" font-size="26" font-weight="700" fill="#1B1F1D">Storylingo</text>
  </g>
  <text x="64" y="230" font-family="Segoe UI, Roboto, sans-serif" font-size="72" font-weight="700" letter-spacing="-2" fill="#1B1F1D">L'anglais s'apprend</text>
  <text x="64" y="312" font-family="Segoe UI, Roboto, sans-serif" font-size="72" font-weight="700" letter-spacing="-2" fill="#2F5D50">par l'histoire.</text>
  <rect x="66" y="340" width="360" height="10" rx="5" fill="#E4A23C"/>
  <text x="64" y="410" font-family="Segoe UI, Roboto, sans-serif" font-size="30" fill="#4E5249">Lire, écouter et réviser, 7 à 10 minutes par jour.</text>
  <text x="64" y="456" font-family="Segoe UI, Roboto, sans-serif" font-size="30" fill="#4E5249">Un parcours guidé de 28 jours, du niveau A2 au B2.</text>
  <g transform="translate(880 170) rotate(6)">
    <rect x="0" y="0" width="230" height="300" rx="20" fill="#2F5D50"/>
    <rect x="8" y="0" width="14" height="300" fill="#3C6B5D"/>
    <text x="30" y="44" font-family="Segoe UI, Roboto, sans-serif" font-size="15" letter-spacing="2" fill="#E9E4D6">STORYLINGO · B1</text>
    <text x="30" y="110" font-family="Segoe UI, Roboto, sans-serif" font-size="34" font-weight="700" fill="#F7F1E6">THE</text>
    <text x="30" y="150" font-family="Segoe UI, Roboto, sans-serif" font-size="34" font-weight="700" fill="#F7F1E6">SPECKLED</text>
    <text x="30" y="190" font-family="Segoe UI, Roboto, sans-serif" font-size="34" font-weight="700" fill="#F7F1E6">BAND</text>
    <text x="30" y="270" font-family="Segoe UI, Roboto, sans-serif" font-size="15" fill="#D7E6DD">Arthur Conan Doyle</text>
  </g>
  <g transform="translate(64 556)">
    <text font-family="Segoe UI, Roboto, sans-serif" font-size="24" font-weight="600" fill="#F7F1E6">Lire · Écouter · Réviser</text>
    <text x="960" font-family="Segoe UI, Roboto, sans-serif" font-size="24" fill="#E4A23C">28 jours</text>
  </g>
</svg>`;

await mkdir('public/og', { recursive: true });
await sharp(Buffer.from(svg)).png({ compressionLevel: 9 }).toFile('public/og/storylingo.png');
console.log('public/og/storylingo.png généré');