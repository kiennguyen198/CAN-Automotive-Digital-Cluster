// Keep the OpenMapTiles road classes, bridge order and zoom-dependent widths.
// Set the same visual hierarchy for surface streets, bridges and tunnels.
const streetPalette = {
    land:       ['#f3f3ed', '#17212e'],
    district:   ['#ecece6', '#1d2735'],
    campus:     ['#ece5d8', '#302f36'],
    medical:    ['#f4e5e7', '#392d39'],
    park:       ['#c4dfc1', '#213e37'],
    water:      ['#a4d8ef', '#1d465d'],
    building:   ['#dedfd9', '#283342'],
    casing:     ['#d5dad7', '#192431'],
    street:     ['#ffffff', '#425060'],
    avenue:     ['#ffffff', '#5d6b7e'],
    highway:    ['#f6d396', '#897c69'],
    highwayRim: ['#dccda9', '#524d49'],
    trail:      ['#cdd5ce', '#35454d'],
    rail:       ['#c5cbd0', '#3c4958'],
    ink:        ['#2c4356', '#e1e9ef'],
    muted:      ['#566c79', '#abbaca'],
    halo:       ['#f9faf8', '#243041'],
    edge:       ['#1c53b6', '#214f82'],
    route:      ['#286ce3', '#74baff'],
    traveled:   ['#8492a2', 'rgba(116,139,161,0.62)'],
    traveledRim:['#526577', 'rgba(96,116,140,0.16)']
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
        // Missing ranks and route references have no label in these layers.
        // Check their type before numeric comparisons on sparse vector tiles.
        if (layer.filter?.[0] === 'all') {
            const key = layer.id.startsWith('poi_r') || layer.id === 'label_country_3' ? 'rank'
                : layer.id.includes('shield') ? 'ref_length' : null;
            if (key) layer.filter.splice(1, 0, ['==', ['typeof', ['get', key]], 'number']);
        }
        layer.layout ??= {};
        // OpenMapTiles and the bundled style's OFM sprite use different
        // names for these places. Keep the original subclass selection for
        // all others and never mark two-wheel parking as a car park.
        if (/^poi_r\d+$/.test(layer.id) && layer.layout['icon-image']) {
            layer.layout['icon-image'] = ['match', ['get', 'class'],
                'office', 'building',
                'swimming_pool', 'swimming',
                'theme_park', 'amusement_park',
                'sports_centre', 'stadium',
                ['gate', 'lift_gate'], 'entrance',
                'atm', 'bank',
                'running', 'pitch',
                'bicycle_parking', 'bicycle',
                'motorcycle_parking', 'marker',
                layer.layout['icon-image']];
            // Retain names even when a future tile references a missing icon.
            layer.layout['icon-optional'] = true;
        }
        if (layer.id === 'building-top') layer.layout.visibility = 'none';
        if (layer.layout['text-field'] && !layer.id.includes('shield') && layer.id !== 'airport') {
            layer.layout['text-field'] = ['coalesce', ['get', 'name:vi'], ['get', 'name'], ['get', 'name_en']];
        }
        if (layer['source-layer'] === 'transportation_name' && !layer.id.includes('shield')) {
            const major = layer.id === 'highway-name-major';
            layer.layout['symbol-spacing'] = major ? 320 : 400;
            layer.layout['text-padding'] = major ? 5 : 7;
            layer.layout['text-pitch-alignment'] = 'viewport';
            layer.layout['text-keep-upright'] = true;
            if (major) layer.layout['text-offset'] = [0, -0.8];
            layer.layout['text-size'] = ['interpolate',['linear'],['zoom'],
                13, major ? 12 : 11, 16, major ? 14 : 12, 18, major ? 15 : 13];
            if (layer.id === 'highway-name-minor') layer.minzoom = 16;
        }
        if (layer.id === 'label_other') layer.minzoom = 12;
        if (layer.id === 'highway-shield-non-us') layer.layout['symbol-spacing'] = 400;
        Object.assign(layer.paint ??= {}, streetPaint(layer, true));
    }
}
