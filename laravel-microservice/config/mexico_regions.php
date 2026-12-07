<?php

/*
|--------------------------------------------------------------------------
| Reviewed Mexican state names
|--------------------------------------------------------------------------
|
| The only place where region (state) spellings are mapped to a canonical
| Mexican state. Matching ignores case, accents, punctuation and repeated
| whitespace, so "Queretaro", "QUERÉTARO" and "Querétaro" need no separate
| entries.
|
| - name: canonical display value stored on destinations.
| - aliases: reviewed alternative names. They are accepted from trusted
|   first-party input and may also confirm a destination's state in fetched
|   source text.
| - input_aliases: short abbreviations accepted only from trusted
|   first-party input. They are too short or too generic to confirm geography
|   in free source text.
|
| Never add a bare "México"/"Mexico": it is ambiguous with the country.
| A value that matches no entry is never guessed into a state.
|
*/

return [
    'states' => [
        'aguascalientes' => ['name' => 'Aguascalientes', 'aliases' => [], 'input_aliases' => ['Ags.']],
        'baja-california' => ['name' => 'Baja California', 'aliases' => ['Baja California Norte'], 'input_aliases' => ['B.C.', 'BC']],
        'baja-california-sur' => ['name' => 'Baja California Sur', 'aliases' => [], 'input_aliases' => ['B.C.S.', 'BCS']],
        'campeche' => ['name' => 'Campeche', 'aliases' => [], 'input_aliases' => ['Camp.']],
        'chiapas' => ['name' => 'Chiapas', 'aliases' => [], 'input_aliases' => ['Chis.']],
        'chihuahua' => ['name' => 'Chihuahua', 'aliases' => [], 'input_aliases' => ['Chih.']],
        'ciudad-de-mexico' => [
            'name' => 'Ciudad de México',
            'aliases' => ['CDMX', 'Mexico City', 'Distrito Federal', 'México, D.F.', 'México D.F.'],
            'input_aliases' => ['D.F.', 'DF'],
        ],
        'coahuila' => ['name' => 'Coahuila', 'aliases' => ['Coahuila de Zaragoza'], 'input_aliases' => ['Coah.']],
        'colima' => ['name' => 'Colima', 'aliases' => [], 'input_aliases' => []],
        'durango' => ['name' => 'Durango', 'aliases' => [], 'input_aliases' => ['Dgo.']],
        'estado-de-mexico' => [
            'name' => 'Estado de México',
            'aliases' => ['Edomex', 'State of Mexico', 'Mexico State', 'Edo. de México', 'Edo. Méx.'],
            'input_aliases' => [],
        ],
        'guanajuato' => ['name' => 'Guanajuato', 'aliases' => [], 'input_aliases' => ['Gto.']],
        'guerrero' => ['name' => 'Guerrero', 'aliases' => [], 'input_aliases' => ['Gro.']],
        'hidalgo' => ['name' => 'Hidalgo', 'aliases' => [], 'input_aliases' => ['Hgo.']],
        'jalisco' => ['name' => 'Jalisco', 'aliases' => [], 'input_aliases' => ['Jal.']],
        'michoacan' => ['name' => 'Michoacán', 'aliases' => ['Michoacán de Ocampo'], 'input_aliases' => ['Mich.']],
        'morelos' => ['name' => 'Morelos', 'aliases' => [], 'input_aliases' => ['Mor.']],
        'nayarit' => ['name' => 'Nayarit', 'aliases' => [], 'input_aliases' => ['Nay.']],
        'nuevo-leon' => ['name' => 'Nuevo León', 'aliases' => [], 'input_aliases' => ['N.L.', 'NL']],
        'oaxaca' => ['name' => 'Oaxaca', 'aliases' => [], 'input_aliases' => ['Oax.']],
        'puebla' => ['name' => 'Puebla', 'aliases' => [], 'input_aliases' => ['Pue.']],
        'queretaro' => ['name' => 'Querétaro', 'aliases' => ['Querétaro Arteaga', 'Querétaro de Arteaga'], 'input_aliases' => ['Qro.']],
        'quintana-roo' => ['name' => 'Quintana Roo', 'aliases' => [], 'input_aliases' => ['Q. Roo']],
        'san-luis-potosi' => ['name' => 'San Luis Potosí', 'aliases' => [], 'input_aliases' => ['S.L.P.', 'SLP']],
        'sinaloa' => ['name' => 'Sinaloa', 'aliases' => [], 'input_aliases' => []],
        'sonora' => ['name' => 'Sonora', 'aliases' => [], 'input_aliases' => ['Son.']],
        'tabasco' => ['name' => 'Tabasco', 'aliases' => [], 'input_aliases' => ['Tab.']],
        'tamaulipas' => ['name' => 'Tamaulipas', 'aliases' => [], 'input_aliases' => ['Tamps.']],
        'tlaxcala' => ['name' => 'Tlaxcala', 'aliases' => [], 'input_aliases' => ['Tlax.']],
        'veracruz' => ['name' => 'Veracruz', 'aliases' => ['Veracruz de Ignacio de la Llave'], 'input_aliases' => ['Ver.']],
        'yucatan' => ['name' => 'Yucatán', 'aliases' => [], 'input_aliases' => ['Yuc.']],
        'zacatecas' => ['name' => 'Zacatecas', 'aliases' => [], 'input_aliases' => ['Zac.']],
    ],
];
