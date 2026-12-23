// Run with Node and @resvg/resvg-js, from this directory.
const fs = require('node:fs')
const {Resvg} = require('@resvg/resvg-js')
const logo = fs.readFileSync('../../Animations/laurier_hawk/art/laurier-golden-hawk.svg','utf8').replace(/^[\s\S]*?<svg[^>]*>/,'').replace('</svg>','')
const poses = fs.readFileSync('poses-v2.png').toString('base64')
const stages = [
 [205,1,'Egg'], [574,2,'First cracks'], [948,3,'Hatchling'], [1327,'4–7','Baby Midas'],
 [201,'8–11','First flight'], [559,'12–17','First jersey'], [904,'18–23','Young adult'], [1300,24,'Adult Midas']
]
const svg = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1536" height="1230" viewBox="0 0 1536 1230" font-family="Arial" font-weight="bold" fill="#351064">
<defs><g id="crest">${logo}</g></defs>
<rect width="1536" height="1230" fill="white"/>
<rect width="1536" height="120" fill="#310762"/>
<use xlink:href="#crest" transform="translate(43 23) scale(.39)"/>
<text x="151" y="77" font-size="48" fill="white" letter-spacing="-1">Midas <tspan fill="#ffca37">/</tspan> From egg to Golden Hawk</text>
<text x="1480" y="70" text-anchor="end" fill="#ffce49" font-size="20" letter-spacing="3">HAWKSTOP  /  24 WEEKS</text>
<g transform="translate(0 120)">
<image width="1536" height="1024" xlink:href="data:image/png;base64,${poses}"/>
<use xlink:href="#crest" transform="translate(546 715) scale(.262)"/>
<use xlink:href="#crest" transform="translate(875 715) scale(.275)"/>
<use xlink:href="#crest" transform="translate(1269 705) scale(.29)"/>
${stages.map(([x,w,name],i)=>`<g text-anchor="middle" transform="translate(${x} ${i<4?421:983})">
<text font-size="16" letter-spacing="2" fill="#784595">${String(w).includes('–')?'WEEKS':'WEEK'} ${w}</text>
<text y="34" font-size="29">${name}</text></g>`).join('\n')}
</g>
<rect y="1219" width="1536" height="11" fill="#febc0f"/>
</svg>`
fs.writeFileSync('Midas-v2.svg',svg)
fs.writeFileSync('Midas-v2.png', new Resvg(svg).render().asPng())
