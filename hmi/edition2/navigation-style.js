// Keep the OpenMapTiles road classes, bridge order and zoom-dependent widths.
// Set the same visual hierarchy for surface streets, bridges and tunnels.
const streetPalette = {
    land:       ['#f3f3ed', '#17232f'],
    district:   ['#ecece6', '#202d39'],
    campus:     ['#ece5d8', '#34343a'],
    medical:    ['#f3e1df', '#3c2e39'],
    park:       ['#c4dfc1', '#21443c'],
    water:      ['#a4d5e9', '#174358'],
    building:   ['#dedfd9', '#293641'],
    casing:     ['#ccd0cb', '#212d37'],
    street:     ['#ffffff', '#435565'],
    avenue:     ['#fffefa', '#697a86'],
    highway:    ['#f6d396', '#9f9078'],
    highwayRim: ['#dec396', '#514f4c'],
    trail:      ['#cdd5ce', '#35454d'],
    rail:       ['#c5cbd0', '#3c4958'],
    ink:        ['#314655', '#e0eafa'],
    muted:      ['#627481', '#a8bac9'],
    halo:       ['#f9faf8', '#243041'],
    edge:       ['#204b9c', '#15395f'],
    route:      ['#286ce3', '#71bfff'],
    traveled:   ['#8492a2', '#5b6d80'],
    traveledRim:['#6a798a', '#344450']
};

function streetPaint(layer, night) {
    const color = key => streetPalette[key][night ? 1 : 0];
    const {id, type} = layer;
    const source = layer['source-layer'];
    if (type === 'background') return {'background-color': color('land')};
    if (type === 'fill') {
        let key = 'district';
        if (source === 'water') key = 'water';
        else if (/wood|grass|park|cemetery/.test(id)) key = 'park';
        else if (id === 'landuse-school') key = 'campus';
        else if (id === 'landuse-hospital') key = 'medical';
        else if (source === 'building') key = 'building';
        else if (/pier|highway-area/.test(id)) key = 'street';
        const paint = {'fill-color': color(key)};
        if (id === 'park') paint['fill-opacity'] = 0.75;
        return paint;
    }
    if (type === 'line') {
        let key = 'rail';
        const major = /motorway|trunk|primary/.test(id);
        if (source === 'waterway' || id === 'ferry') key = 'water';
        else if (id.includes('casing')) key = major ? 'highwayRim' : 'casing';
        else if (major) key = 'highway';
        else if (id.includes('secondary-tertiary')) key = 'avenue';
        else if (/path|track/.test(id)) key = 'trail';
        else if (/^highway-|^bridge-|^tunnel-/.test(id) && !id.includes('railway')) key = 'street';
        return {'line-color': color(key)};
    }
    if (type === 'symbol' && layer.layout?.['text-field']) {
        // The route shields have a light sprite in both themes.
        if (id.includes('shield')) return {'text-color': '#283e52', 'text-halo-width': 0};
        const major = id === 'highway-name-major' || /^label_(city|country)/.test(id);
        return {'text-color': color(major ? 'ink' : 'muted'), 'text-halo-color': color('halo'),
                'text-halo-width': major ? 1.5 : 1.1, 'text-halo-blur': 0.25};
    }
    return {};
}

function prepareDrivingStyle(style) {
    for (const layer of style.layers) {
        layer.layout ??= {};
        if (layer.id === 'building-top') layer.layout.visibility = 'none';
        if (layer.layout['text-field'] && !layer.id.includes('shield') && layer.id !== 'airport') {
            layer.layout['text-field'] = ['coalesce', ['get', 'name:vi'], ['get', 'name'], ['get', 'name_en']];
        }
        if (layer['source-layer'] === 'transportation_name' && !layer.id.includes('shield')) {
            layer.layout['symbol-spacing'] = layer.id === 'highway-name-major' ? 280 : 360;
            layer.layout['text-padding'] = 4;
            if (layer.id === 'highway-name-minor') layer.minzoom = 16;
        }
        if (layer.id === 'label_other') layer.minzoom = 12;
        if (layer.id === 'highway-shield-non-us') layer.layout['symbol-spacing'] = 400;
        Object.assign(layer.paint ??= {}, streetPaint(layer, true));
    }
}
