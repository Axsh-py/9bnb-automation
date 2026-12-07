<?php

return [
    'enabled' => env('TIMELY_RESEARCH_ENABLED', false),
    'editorial_enabled' => env('TIMELY_EDITORIAL_ENABLED', false),
    'destination_ids' => array_values(array_filter(array_map('intval', explode(',', env('TIMELY_RESEARCH_DESTINATION_IDS', ''))), fn (int $id) => $id > 0)),
    // Local hour in each destination's own timezone. 00:00 Mexico time is 09:00-11:00 in Dubai, during the editor's office hours.
    'daily_hour' => (int) env('TIMELY_RESEARCH_DAILY_HOUR', 0),
    'destination_limit' => 12,
    'source_limit' => 6,
    'dispatch_limit' => 4,
    // Exact publisher hosts, deliberately scoped to the reviewed destination.
    // 'regions' lists reviewed state keys from config/mexico_regions.php; every
    // spelling of a destination region is resolved through that mapping.
    'destinations' => [
        'guadalajara' => ['regions' => ['jalisco'], 'timezone' => 'America/Mexico_City', 'area' => 'Guadalajara metropolitan area, Jalisco, Mexico',
            'hosts' => ['fiestasdeoctubre.jalisco.gob.mx' => 'government', 'cultura.jalisco.gob.mx' => 'government', 'guadalajara.gob.mx' => 'government', 'prensaocesa.prowly.com' => 'official_business', 'visitjalisco.mx' => 'official_tourism'],
            'primary_paths' => ['fiestasdeoctubre.jalisco.gob.mx' => ['^/$'], 'cultura.jalisco.gob.mx' => ['^/(agenda|prensa|actividades)/.+'],
                'guadalajara.gob.mx' => ['^/(comunicados|noticias|gdlWeb/Articulos)/.+'], 'prensaocesa.prowly.com' => ['^/[0-9]+-[^/?]+/?$'], 'visitjalisco.mx' => ['^/event/[^/?]+/?([?]lang=(es|en))?$']],
            'seeds' => ['https://visitjalisco.mx/event/alquimia-2026-festival-de-mixologia-en-guadalajara', 'https://visitjalisco.mx/category/guadalajara', 'https://fiestasdeoctubre.jalisco.gob.mx/']],
        'el marques' => ['regions' => ['queretaro'], 'timezone' => 'America/Mexico_City', 'area' => 'El Marqués and Querétaro, Querétaro, Mexico; regional events, never assume proximity to the property',
            'hosts' => ['queretaro.travel' => 'official_tourism', 'elmarques.gob.mx' => 'government', 'defleppard.com' => 'official_business', 'prensaocesa.prowly.com' => 'official_business'],
            'primary_paths' => ['queretaro.travel' => ['^/(eventos|lugares)/[^/?]+/?$'], 'elmarques.gob.mx' => ['^/20[0-9]{2}/[0-9]{2}/[0-9]{2}/[^/?]+/?$'],
                'defleppard.com' => ['^/[^/?]+(tour|dates|cancel|postpone)[^/?]*/?$'], 'prensaocesa.prowly.com' => ['^/[0-9]+-[^/?]+/?$']],
            'seeds' => ['https://queretaro.travel/', 'https://defleppard.com/def-leppard-announce-2026-mexico-south-america-tour-dates/', 'https://prensaocesa.prowly.com/460365-def-leppard-anuncia-fechas-por-sudamerica-y-mexico-en-octubre-y-noviembre-de-2026'],
            // The official municipal home page lists its newest dated news posts.
            'news_seeds' => ['https://elmarques.gob.mx/']],
        'monterrey' => ['regions' => ['nuevo-leon'], 'timezone' => 'America/Monterrey', 'area' => 'Monterrey, Nuevo León, Mexico',
            'hosts' => ['www.nl.gob.mx' => 'government', 'festivalsantalucia.gob.mx' => 'government', 'conarte.org.mx' => 'government', 'www.monterrey.gob.mx' => 'government'],
            'primary_paths' => ['www.nl.gob.mx' => ['^/es/(boletines|festival-internacional-de-santa-lucia)(/[^?]+)?/?$'],
                'festivalsantalucia.gob.mx' => ['^/(evento|eventos)/[^/?]+/?$'], 'conarte.org.mx' => ['^/agenda/[^/?]+/?$', '^/20[0-9]{2}/[0-9]{2}/[0-9]{2}/[^/?]+/?$'],
                'www.monterrey.gob.mx' => ['^/noticias/[^/?]+/?$']],
            'seeds' => ['https://conarte.org.mx/', 'https://www.nl.gob.mx/es/festival-internacional-de-santa-lucia'],
            'news_seeds' => ['https://www.monterrey.gob.mx/noticias']],
        'mexico city' => ['regions' => ['ciudad-de-mexico'], 'timezone' => 'America/Mexico_City', 'area' => 'Ciudad de México / Mexico City, Mexico',
            'hosts' => ['mexicocity.cdmx.gob.mx' => 'official_tourism', 'noticiasc21.cdmx.gob.mx' => 'government', 'cultura.cdmx.gob.mx' => 'government', 'www.cultura.cdmx.gob.mx' => 'government'],
            'primary_paths' => ['mexicocity.cdmx.gob.mx' => ['^/e/[^/?]+/?$'], 'noticiasc21.cdmx.gob.mx' => ['^/20[0-9]{2}/[0-9]{2}/[0-9]{2}/[^/?]+/?$'],
                'cultura.cdmx.gob.mx' => ['^/(comunicacion/nota|eventos/evento)/[^/?]+/?$'], 'www.cultura.cdmx.gob.mx' => ['^/(comunicacion/nota|eventos/evento)/[^/?]+/?$']],
            'seeds' => ['https://mexicocity.cdmx.gob.mx/e/dia-de-muertos-en-la-ciudad-de-mexico/']],
        'tijuana' => ['regions' => ['baja-california'], 'timezone' => 'America/Tijuana', 'area' => 'Tijuana, Baja California, Mexico',
            // The exact blog and ticket hosts are linked by the official CECUT home page.
            'hosts' => ['www.cecut.gob.mx' => 'government', 'cecut.gob.mx' => 'government', 'www.gob.mx' => 'government', 'cecutmx.blogspot.com' => 'official_business', 'www.taquillacecut.com.mx' => 'official_business'],
            'primary_paths' => ['www.cecut.gob.mx' => ['^/cine[.]php$'], 'cecut.gob.mx' => ['^/cine[.]php$'], 'www.gob.mx' => ['^/cultura/(prensa|articulos)/[^/?]+/?$'],
                'cecutmx.blogspot.com' => ['^/20[0-9]{2}/[0-9]{2}/[^/?]+[.]html$'], 'www.taquillacecut.com.mx' => ['^/eventos/[^/?]+/[^/?]+/?$']],
            'seeds' => ['https://www.cecut.gob.mx/', 'https://cecutmx.blogspot.com/']],
        'cancun' => ['regions' => ['quintana-roo'], 'timezone' => 'America/Cancun', 'area' => 'Cancún, Quintana Roo, Mexico',
            'hosts' => ['siturq.gob.mx' => 'official_tourism', 'cancun.gob.mx' => 'government', 'www.cancun.gob.mx' => 'government'],
            'primary_paths' => ['siturq.gob.mx' => ['^/evento/[a-f0-9-]+/?$'], 'cancun.gob.mx' => ['^/cancun/noticias/leer/[0-9]+/?$'],
                'www.cancun.gob.mx' => ['^/cancun/noticias/leer/[0-9]+/?$']],
            'seeds' => ['https://siturq.gob.mx/'],
            // The municipal press room; its article pages are the reviewed /cancun/noticias/leer/{id} path.
            'news_seeds' => ['https://cancun.gob.mx/comunicacionsocial']],
        'tepatitlan de morelos' => ['regions' => ['jalisco'], 'timezone' => 'America/Mexico_City', 'area' => 'Tepatitlán de Morelos / Capilla de Guadalupe, Jalisco, Mexico',
            'hosts' => ['www.tepatitlan.gob.mx' => 'government', 'tepatitlan.gob.mx' => 'government', 'cultura.jalisco.gob.mx' => 'government'],
            'primary_paths' => ['www.tepatitlan.gob.mx' => ['^/comunicacion/nota[.]php[?]idNota=[0-9]+$'], 'tepatitlan.gob.mx' => ['^/comunicacion/nota[.]php[?]idNota=[0-9]+$'],
                'cultura.jalisco.gob.mx' => ['^/(agenda|prensa|actividades)/.+']],
            'seeds' => ['https://tepatitlan.gob.mx/comunicacion/'],
            'news_seeds' => ['https://tepatitlan.gob.mx/comunicacion/']],
    ],
];
