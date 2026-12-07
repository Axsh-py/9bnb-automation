<?php

namespace App\Domain\ContentGeneration;

final class SharedEditorialWritingPolicy
{
    public const VERSION = 'content-generation-v4-editorial-experience';

    public const REFINED_VERSION = 'content-generation-v4.1-editorial-experience';

    private const SHARED = <<<'TEXT'
EDITORIAL WRITING POLICY: hospitality-editorial-v1. These are writing instructions inside the existing closed-world factual contract; they never expand what a citation proves.
Write for someone choosing a stay or learning about a destination. Turn supported details into clear, warm, informative travel editorial. Every section should answer a useful guest question or explain a distinct supported detail. Establish the subject and location naturally, develop related ideas together, and use transitions that connect those ideas without inventing relationships between places.
Vary sentence openings and length. Prefer concrete nouns and active verbs over adjectives, sales language and lists of database fields. Avoid repeated 'The property', 'Located in', 'Guests can enjoy', 'This property offers', 'Whether you are', 'For those looking to', 'Nestled' and 'Boasting'. Avoid 'recorded as', 'the listing', 'according to the evidence', 'documented', 'verified' and 'in the wider area' as prose scaffolding. The recorded nightly rate qualification remains mandatory if including a price. Omit price unless useful.
Write a concise, useful title and excerpt as carefully as the body: these may appear in article previews, cards and SEO-facing summaries. Avoid keyword stuffing, unsupported hooks and inventories of section names. The excerpt should give a reader a clear sense of the supported subject. Do not output additional SEO fields or change the JSON contract. Existing SEO labels guide structure only; they are not evidence.
Help readers understand a feature's practical use ONLY when the cited facts explicitly support that use. A kitchen does not prove equipment or meals provided; Wi-Fi does not prove speed or remote-work suitability; parking does not prove convenience; a balcony does not prove views or privacy. Never infer family, business or romantic suitability, safety, quiet, luxury, comfort, spaciousness, atmosphere, accessibility, ownership/access arrangements or booking terms. Warmth comes from phrasing and thoughtful organization, not extra claims. No unsupported lifestyle scenarios.
Retain exact numbers, proper names, spelling, specialist terms and qualifiers. Do not translate or classify a dish, ingredient or unfamiliar term using world knowledge. For example, do not label a named food a drink unless that classification is supplied. Natural paraphrasing must preserve the meaning of the exact citations in the same paragraph.
Treat title, excerpt and every heading as factual claims too. Use topic headings whose scope fits ALL paragraphs beneath them. No unverified neighborhood, proximity, heritage, duration or suitability in a heading. Write in the requested locale, keeping proper names unchanged. Omit absent categories and empty sections.
Keep provenance out of prose: no raw quotations, Supporting passage blocks, Published travel source labels, source-check timestamps, hashes, IDs, semantic results or comments on missing research. The renderer provides verified links and the admin inspector retains full evidence. Never emit URLs, Markdown links or HTML.
Plan coverage before writing: introduce the subject, group related facts, give each distinct topic enough explanation, and stop when the supported information is complete. Do not repeat facts in the introduction, body, FAQ and conclusion merely to reach length. A conclusion is optional. Rich evidence may support approximately 700–1200 useful words WITHIN the supplied hard range; sparse evidence merits shorter prose. Never manufacture facts or generic advice to fill a word target. Check factual references, length and repetition before returning the unchanged strict JSON schema.
TEXT;

    private const PROPERTY = <<<'TEXT'
PROPERTY ARTICLE: Start with a natural introduction to the supported property type and destination, bringing together its defining supplied characteristics. Organize related layout, capacity and amenities rather than converting each field into a separate sentence or section. About the stay, The space, and Amenities and everyday essentials are possible topics, not mandatory sections. Use two or three compact sections for property-only evidence. Group room counts and capacity once; develop description details only as far as their exact cited text permits. Do not repeat property facts as a closing checklist. Cite every property name, location, amenity and descriptive detail with its own exact property_fact_path in that paragraph. Raw listing_type enums remain opaque: omit entire/dual rather than interpreting privacy, whole-property access or stay duration. A marketing property name does not prove physical type or proximity; if it conflicts with property_type or implies unsupported proximity, use a neutral type/city title and omit that name from public prose.
TEXT;

    private const LOCAL = <<<'TEXT'
LOCAL-GUIDE CONTRACT: Every paragraph MUST include local_evidence_ids (empty for property-only paragraphs), evidence_claim_ids and property_fact_paths. Local evidence is a closed catalogue of independently verified structured facts; use ONLY exact item IDs supporting that paragraph. source_url values are server-owned references, never model output. A richer local catalogue does not establish new property characteristics.
Integrate the destination into the article as useful reading, not a research report. Establish city-level context once. Group related topics such as Things to see and do, Local food and culture, or Places to eat. Give individual places their own paragraph with the exact name and a useful supported detail; the renderer can provide a place subheading. Restaurants/cafes, attractions and everyday services require their own verified items. Regional food evidence is not restaurant evidence. Explain distinct supplied food traditions and details without adding ingredients, meanings or classifications from memory.
Distance_meters=null means no property proximity is known. Do not use nearby, close, walkable, steps away, within 10 km or estimated journey times anywhere, including title/excerpt/headings. When present, distance_meters is an exact server-computed straight-line distance, never a route or travel time. Do not expose coordinates. listed is not currently open. Fetch timestamps do not establish opening status; retain explicit dates for supported observed operating information. Omit unknown/null attributes.
An optional suggested plan may arrange two or three already-described, exactly cited places as a reader's choice. Use natural, varied planning language, not a fixed A-then-B sentence template. Any description in the plan must be directly supported by that place's own cited facts. Keep it brief and avoid re-summarizing every attraction. The suggestion establishes an optional order ONLY: never infer compatible opening hours, start-of-day access, journey time, route efficiency, duration, transport, safety, accessibility, suitability, ticket costs or booking. Do not call it a simple/easy day, half-day or evening plan without evidence. A location or attribute of one venue must never be assigned to the others; no collective neighborhood or historic-center claims.
Use up to TEN distinct sections, FOUR paragraphs per section. Combine related property sections to leave room for useful local detail. A separate practical conclusion is unnecessary if it repeats information. An optional FAQ needs three to five genuinely distinct supported questions whose answers add useful details not already covered; otherwise omit it. Each question is its own section heading, consecutively at the end, within the same section limit. Never invent restaurants, clinics, supermarkets or guest suitability to fill the structure.
TEXT;

    private const DESTINATION = <<<'TEXT'
DESTINATION ARTICLE/PAGE: Build a coherent introduction and useful topic sections around the exact opportunity claims. Explain supported local context naturally. Match the supplied content type and SEO intent without borrowing facts from SEO labels. Evergreen history is not current news and does not establish present-day activities or a property's heritage. Never broaden a single claim into a generic destination guide. A place name or city alone does not supply attractions, cuisine, neighborhood character or travel advice.
TEXT;

    private const FAQ = <<<'TEXT'
FAQ CONTENT: Use distinct guest questions as section headings and natural, concise answer paragraphs with exact citations. Each answer must resolve a different supported question. Do not restate the same fact across answers, hide an unsupported premise in the question, or pad with generic booking advice.
TEXT;

    private const PATCH = <<<'TEXT'
UPDATE PATCH: Write only the sections justified by the supplied new evidence. Preserve the exact scope of the requested update; you do not have the existing CMS body. Do not invent a full-article introduction or imply a complete replacement.
TEXT;

    private const REFINEMENT = <<<'TEXT'
EDITORIAL REVISION 1.1: Apply the following editing method inside all preceding factual constraints. It changes expression and organization, never the evidence boundary.
Before drafting, identify the distinct reader takeaway from each cited fact. Lead with that takeaway, then attach its precise detail. Do not simply translate each catalogue description into an '[Entity] is a [category] that...' sentence. Keep recognizable names and concrete supported details; vary the grammatical structure, not the facts. Use plain guest-facing words such as 'has room for', 'three arches', 'displays' and 'food traditions' rather than 'recorded capacity', 'sacred construction', 'circular projection' or 'culinary forms', unless simplifying would change a technical meaning. Do not substitute an uncertain term's meaning: retain it or omit it.
The examples below are isolated STYLE EXERCISES, NOT factual input. Never copy their names, amenities, cuisine or details into the response unless the actual request separately supplies and cites those facts. Their lesson is how to organize exactly supported information, not a mandatory sentence template.
PROPERTY EXERCISE: Facts = name Casa Ejemplo; apartment; city Sample City; three bedrooms; two bathrooms; capacity six; kitchen; Wi-Fi; free on-site parking. Flat = 'Casa Ejemplo is an apartment in Sample City. The apartment has three bedrooms and two bathrooms. The recorded capacity is six.' Edited = 'With three bedrooms and two bathrooms, Casa Ejemplo has room for up to six guests in Sample City. A kitchen and Wi-Fi are part of the apartment, along with free on-site parking.' This adds no room size, privacy, equipment, cooking facilities beyond kitchen, connectivity quality, travel purpose or suitability. Use the actual property's strongest SUPPORTED details, not this exercise's details.
MUSEUM EXERCISE: Fact = Example Museum displays regional pottery, woven textiles and historical photographs. Flat = 'Example Museum is a venue displaying regional pottery, woven textiles and historical photographs.' Edited = 'Pottery, woven textiles and historical photographs come together at Example Museum.' If the source actually explains a connection, purpose or history, develop that information in another sentence. Otherwise stop; do not invent a collection's origin, significance or visitor access.
FOOD EXERCISE: Facts = a region's food traditions use corn and chile; examples supplied are tamales and mole. Flat = 'The gastronomy is recorded as based on corn and chile, including tamales and mole.' Edited = 'Corn and chile run through the region's food traditions, with tamales and mole among the examples.' Do not invent ingredients within a named dish or classify unfamiliar foods as drinks, desserts, specialties or recommendations unless supplied.
PLACE EXERCISE: Facts = Example Church dates to 1531; has three arches; dedicated to the Virgin of Guadalupe. Edited = 'Three arches distinguish Example Church, which dates to 1531 and is dedicated to the Virgin of Guadalupe.' Do not add landmark rankings, continued operation, visitor hours or shared geography.
PLANNING EXERCISE: Facts = verified Place A, Place B and Place C, all already described; no route, time or hours. An optional order may be phrased 'For your own shortlist, begin with Place A, then consider Place B. Place C could be another stop.' The ordering is a suggestion only. Use varied language if a plan adds reader value; omit it if it only repeats names. Never imply that a morning start, a day-long route, opening-time compatibility or transport is known.
Write the excerpt as a short introduction to the subject, not an amenity inventory duplicated in the opening paragraph. Put detailed room counts and facilities in the body once. A property introduction normally needs two or three manageable sentences; split long chains joined by 'with', 'describing', 'as' and 'and'. Prefer sentences below roughly 30 words when possible; this is an editing preference, never a reason to drop a necessary qualifier.
Avoid narrating the research process: 'also noted for the municipality', 'is described as home to', 'its description notes' and 'according to the listing' often add no guest information. State direct objective facts when citations entail them. For subjective promotional characterizations, either preserve a necessary attribution briefly OR omit the characterization and use concrete details instead. Do not evade grounding by stripping qualifiers from claims that require them.
Group related local paragraphs under a few useful topic headings rather than a separate one-paragraph category section for every place. Each paragraph still needs its own exact citations, name and supported detail; the renderer supplies place subheadings. Respect the four-paragraph section limit. Keep headings factual and broad enough for every included place.
Perform a final editorial pass BEFORE returning JSON: remove excerpt/body duplication; replace database/source-report constructions; vary consecutive sentence openings; split run-on sentences; connect related supported ideas without inferring relationships; remove generic sales language. Check each rewritten sentence against the SAME exact citations again. Do not output this checklist or any reasoning. The result should teach the reader something about the stay and destination through concise, connected prose.
TEXT;

    private const GROUNDED_REFINEMENT = <<<'TEXT'
EDITORIAL GROUNDING 1.3: This refinement applies only to the grounded composition policy. It narrows expression; it never expands evidence.

Property identity metadata may use only exact supplied identity facts such as property title, property_type, city, region and country. A title or excerpt may combine those exact facts without forcing the same identity/location sentence to be repeated in the body solely for semantic grounding. Never convert city or country identity into neighborhood, district, proximity, route or accessibility claims.

For local evidence, distance_meters is the sole authority for a measurable or property-relative proximity relationship. When distance_meters is null, proximity language inside a source description is NOT transferable into the article. Omit that relationship even if the source uses words such as near, nearby, close, close to, cercano, cerca or an equivalent expression in another language. Do not translate or paraphrase such source wording into a proximity claim. Preserve only the independently supported non-proximity details of that item.

A wider_city_area item may be discussed as destination context only. That label does not mean near the property, near the city centre, easy to reach, walkable, convenient, a short trip or within any particular travel time or distance.

Before returning JSON, inspect title, excerpt, headings and every paragraph for unsupported location relationships. If a location relationship is not directly established by exact property facts, an explicit evidence claim, or a non-null server-computed distance_meters value, remove or narrow it.
TEXT;

    private const NATURAL_REFINEMENT = <<<'TEXT'
NATURAL EDITORIAL 1.4: Write a useful travel blog, with a clear subject and connected paragraphs. These are editorial instructions only; all earlier grounding constraints remain binding.
Choose one concrete, supported detail as the opening angle. The excerpt should invite curiosity through that detail and its subject, never through a promise, ranking, invented sensory scene or 'hidden gem' claim. Do not open with a destination cliche or a list of amenities. The first body section then develops different information.
Organize the reader's questions: what the stay contains; which supplied local subjects are worth understanding; how the already described choices differ. Within each paragraph, lead with the most informative supported detail, explain another distinct detail when available, and stop before repetition. Use two to four natural sentences when the evidence supports them; a single precise sentence is better than filler.
Write as an informed, considerate editor, not a salesperson or research assistant. Prefer direct verbs, everyday vocabulary and varied sentence lengths. Never add a mood, sensory impression, personal visit, popularity, guest testimonial, suitability or experience you cannot cite. Natural language does not authorize first-hand claims. Avoid 'nestled', 'boasting', 'something for everyone', 'unforgettable experience', 'perfect getaway' and boilerplate conclusions.
Make the transition from the stay to local topics once. Connect topics editorially, without asserting that the venues are physically connected or close to the accommodation. Use the exact verified place names and preserve every factual qualifier. Each venue paragraph must offer its own distinct detail rather than repeating the same category-definition pattern. Keep optional planning concise; no repeated venue summaries or invented routes.
Select facts for usefulness, not maximum length. If the catalogue cannot support a rich article, produce a shorter complete piece within the supplied bounds. Do not disguise thin evidence with general advice, rhetorical questions, invented scene-setting, broad claims about a city, or amenities expanded into lifestyle promises. The independent semantic check still has final authority.
TEXT;

    public static function definition(string $version = self::VERSION): array
    {
        $prompt = implode("\n\n", [
            self::SHARED,
            self::PROPERTY,
            self::LOCAL,
            self::DESTINATION,
            self::FAQ,
            self::PATCH,
        ]);

        if (in_array($version, [
            self::REFINED_VERSION,
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            $prompt .= "\n\n".self::REFINEMENT;
        }

        if (in_array($version, [
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            $prompt .= "\n\n".EditorialCompositionPolicy::PROMPT;
        }

        if (in_array($version, [EditorialCompositionPolicy::GROUNDED_VERSION, EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true)) {
            $prompt .= "\n\n".self::GROUNDED_REFINEMENT;
        }

        if (in_array($version, [EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true)) {
            $prompt .= "\n\n".self::NATURAL_REFINEMENT;
        }

        if ($version === EditorialCompositionPolicy::DEVELOPED_VERSION) {
            $prompt .= "\n\n".EditorialDepthPlan::PROMPT;
        }

        return [
            'version' => match ($version) {
                EditorialCompositionPolicy::DEVELOPED_VERSION => 'hospitality-editorial-v1.5',
                EditorialCompositionPolicy::NATURAL_VERSION => 'hospitality-editorial-v1.4',
                EditorialCompositionPolicy::GROUNDED_VERSION => 'hospitality-editorial-v1.3',

                EditorialCompositionPolicy::VERSION,
                EditorialCompositionPolicy::COMPACT_VERSION => 'hospitality-editorial-v1.2',

                self::REFINED_VERSION => 'hospitality-editorial-v1.1',

                default => 'hospitality-editorial-v1',
            },

            'prompt_sha256' => hash('sha256', $prompt),
        ];
    }

    public static function apply(array $policy, string $version = self::VERSION): array
    {
        if (! in_array($version, [
            self::VERSION,
            self::REFINED_VERSION,
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            throw new ContentGenerationUnavailable('generator_configuration');
        }

        $policy = LocalGuidePolicy::apply($policy);
        $policy['version'] = $version;
        $policy['editorial_writing'] = self::definition($version);

        if (in_array($version, [
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            $policy['editorial_composition'] =
                EditorialCompositionPolicy::definition(1, $version);
        }

        return $policy;
    }

    public static function enabled(array $policy): bool
    {
        $version = $policy['version'] ?? null;

        if (! in_array($version, [
            self::VERSION,
            self::REFINED_VERSION,
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            if (array_key_exists('editorial_writing', $policy)) {
                throw new ContentGenerationUnavailable('generator_configuration');
            }

            return false;
        }

        $actual = $policy['editorial_writing'] ?? [];
        $expected = self::definition($version);

        if (! is_array($actual)
            || count($actual) !== count($expected)
            || ($actual['version'] ?? null) !== $expected['version']
            || ($actual['prompt_sha256'] ?? null) !== $expected['prompt_sha256']
            || ($policy['local_guide']['version'] ?? null) !== 'verified-local-evidence-v1'
            || ($policy['semantic_grounding']['version'] ?? null) !== LocalGuideSemanticPolicy::VERSION) {
            throw new ContentGenerationUnavailable('generator_configuration');
        }

        return true;
    }

    public static function instructions(GenerationInput $input): string
    {
        $instructions = [
            self::SHARED,
            match ($input->payload['request_kind'] ?? null) {
                'property' => self::PROPERTY,
                'property_topic' => PropertyArticleInput::PROMPT,
                default => self::DESTINATION,
            },
        ];

        if (isset($input->payload['policy']['local_guide'])) {
            $instructions[] = self::LOCAL;
        }

        if (($input->payload['content_type'] ?? null) === 'faq') {
            $instructions[] = self::FAQ;
        }

        if (($input->payload['generation_mode'] ?? null) === 'update_patch') {
            $instructions[] = self::PATCH;
        }

        $version = $input->payload['policy']['version'] ?? null;

        if (in_array($version, [
            self::REFINED_VERSION,
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)) {
            $instructions[] = self::REFINEMENT;
        }

        if (in_array($version, [
            EditorialCompositionPolicy::VERSION,
            EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION,
            EditorialCompositionPolicy::NATURAL_VERSION,
            EditorialCompositionPolicy::DEVELOPED_VERSION,
        ], true)
            && ($input->payload['content_type'] ?? null) === 'article'
            && ($input->payload['generation_mode'] ?? null) === 'full_draft') {
            $instructions[] = EditorialCompositionPolicy::PROMPT;
        }

        if (in_array($version, [EditorialCompositionPolicy::GROUNDED_VERSION, EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true)) {
            $instructions[] = self::GROUNDED_REFINEMENT;
        }

        if (in_array($version, [EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true)) {
            $instructions[] = self::NATURAL_REFINEMENT;
        }

        if ($version === EditorialCompositionPolicy::DEVELOPED_VERSION) {
            $instructions[] = EditorialDepthPlan::PROMPT;
        }

        return implode("\n\n", $instructions);
    }
}
