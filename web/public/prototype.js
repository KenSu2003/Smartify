(function(scope){
  'use strict';
  // Coordinates are measured in the original 562 × 1000 team video still.
  // Only the viewport is cropped. The embedded photograph is an unretouched JPEG
  // conversion of audit/20261014_124311-1.png, with no synthetic hardware details.
  const image={src:'assets/prototype-oct14.jpg',width:562,height:1000,alt:'The October 14 Smartify prototype on a breadboard, with a Nano controller, driver, coin motor, external pouch battery and power module.'};
  const crop={x:26,y:380,width:536,height:340};
  const parts={
    controller:{center:[167,557],marker:[165,556],outline:[[112,521],[240,548],[224,600],[99,572]]},
    driver:{center:[335,548],marker:[371,515],outline:[[315,516],[367,530],[352,579],[305,562]]},
    motor:{center:[274,466],marker:[273,445],outline:[[261,455],[282,454],[290,473],[278,483],[260,476]]},
    battery:{center:[499,555],marker:[500,550],outline:[[461,486],[550,499],[542,632],[445,612]]},
    power:{center:[308,600],marker:[320,657],outline:[[262,568],[369,586],[362,629],[249,609]]}
  };
  function markerLayout(width){return Object.entries(parts).map(([part,p])=>({part,x:(p.marker[0]-crop.x)/crop.width*width,y:(p.marker[1]-crop.y)/crop.width*width}));}
  function region(part,width){
    const points=parts[part]?.outline;if(!points)return null;
    const xs=points.map(p=>p[0]),ys=points.map(p=>p[1]),scale=width/crop.width;
    return {x:(Math.min(...xs)-crop.x)*scale,y:(Math.min(...ys)-crop.y)*scale,width:(Math.max(...xs)-Math.min(...xs))*scale,height:(Math.max(...ys)-Math.min(...ys))*scale};
  }
  function selection(part){const p=parts[part];return p?`<polygon points="${p.outline.map(v=>v.join(',')).join(' ')}" class="sf-photo-outline-shadow"/><polygon points="${p.outline.map(v=>v.join(',')).join(' ')}" class="sf-photo-outline"/>`:'';}
  function selectionLabel(part,labels){return parts[part]?labels[part].short:labels[part].short+' · Not shown in this prototype';}
  function markup(selected,labels){
    const leaders=Object.values(parts).filter(p=>Math.hypot(p.center[0]-p.marker[0],p.center[1]-p.marker[1])>5).map(p=>`<line x1="${p.center[0]}" y1="${p.center[1]}" x2="${p.marker[0]}" y2="${p.marker[1]}"/>`).join('');
    const markers=markerLayout(100).map(p=>`<button type="button" id="sf-photo-${p.part}" class="sf-photo-marker cursor-interaction" data-action="select-part" data-part="${p.part}" aria-label="Inspect ${labels[p.part].name} in prototype photo" aria-pressed="${p.part===selected}" style="left:${p.x}%;top:${p.y/(crop.height/crop.width)}%"><span aria-hidden="true"></span></button>`).join('');
    return `<figure class="sf-prototype-photo" data-selected="${selected}"><div class="sf-photo-crop" role="group" aria-label="Select a photographed component" style="aspect-ratio:${crop.width}/${crop.height}"><img class="sf-photo-image" data-prototype-image="true" src="${image.src}" width="${image.width}" height="${image.height}" alt="${image.alt}" draggable="false" style="width:${image.width/crop.width*100}%;left:${-crop.x/crop.width*100}%;top:${-crop.y/crop.height*100}%"><svg class="sf-photo-overlay" viewBox="${crop.x} ${crop.y} ${crop.width} ${crop.height}" aria-hidden="true"><g class="sf-photo-leaders">${leaders}</g><g class="sf-photo-selection-shape">${selection(selected)}</g></svg>${markers}</div><figcaption><p class="sf-photo-current">${selectionLabel(selected,labels)}</p><p class="sf-photo-source">Oct 14, 2026 · Team video still</p></figcaption><div class="sf-photo-error" role="status"><p>Prototype photo unavailable.</p><button type="button" class="sf-text-action cursor-interaction" data-action="inside-view" data-view="model">Return to 3D Model</button></div></figure>`;
  }
  const api={image,crop,parts,markerLayout,region,selection,selectionLabel,markup};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifyPrototype=api;
})(globalThis);
