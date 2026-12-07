<?php

namespace App\Http\Controllers;

use App\Domain\ContentAutomation\DemoJournal;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Models\ContentDraft;
use App\Models\PropertySnapshot;
use Closure;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;

final class DemoJournalController extends Controller
{
    public function index(Request $request, DemoJournal $journal): Response
    {
        $filters = $request->validate(['q' => 'nullable|string|max:120', 'city' => 'nullable|string|max:120', 'page' => 'nullable|integer|min:1|max:100000']);
        $search = trim($filters['q'] ?? '');
        $city = $filters['city'] ?? '';

        return $this->readSnapshot(function () use ($journal, $search, $city, $filters): Response {
            $stories = $journal->listing($search, $city, (int) ($filters['page'] ?? 1))
                ->appends(array_filter(['q' => $search, 'city' => $city]));

            return response()->view('content-studio.demo-index', [
                'stories' => $stories, 'destinations' => $journal->destinations(), 'search' => $search, 'city' => $city,                'revision' => $journal->revision(), 'updatesUrl' => route('studio.demo.updates', absolute: false),
            ]);
        });
    }

    public function show(string $property, DemoJournal $journal, PublicContentArticle $articles): Response
    {
        return $this->readSnapshot(function () use ($property, $journal, $articles): Response {
            $story = $journal->story($property);
            abort_if($story === null, 404);

            return response()->view('content-studio.demo-story', [
                'story' => $story,
                'timelySection' => $story['available'] ? app(TimelyEditorials::class)->forProperty($story['property']) : null,
                'publicArticle' => $story['available'] ? $articles->forDraft(ContentDraft::findOrFail($story['draft_id'])) : null,
                'moreArticles' => $journal->articles(PropertySnapshot::where('public_id', $story['property'])->value('source_property_id'), 6),
                'events' => $journal->events($story['property']),
                'revision' => $journal->revision($property),
                'updatesUrl' => route('studio.demo.updates', ['property' => $property], absolute: false),
            ]);
        });
    }

    /** Real past content shown with the date it was actually written; never presented as current. */
    public function archive(string $kind, int $id, DemoJournal $journal, PublicContentArticle $articles): Response
    {
        return $this->readSnapshot(function () use ($kind, $id, $journal, $articles): Response {
            $entry = $journal->archiveEntry($kind, $id);
            abort_if($entry === null, 404);
            $publicArticle = null;
            if ($kind === 'article') {
                // The only hold on an archived article is that its event dates passed; the archive notice states that instead.
                $publicArticle = array_diff_key($articles->forDraft(ContentDraft::findOrFail($id)), ['quality_notice' => true]);
            }

            return response()->view('content-studio.demo-archive', [
                'story' => $entry, 'publicArticle' => $publicArticle,
                'revision' => $journal->revision($entry['property']),
                'updatesUrl' => route('studio.demo.updates', ['property' => $entry['property']], absolute: false),
            ]);
        });
    }

    public function article(int $draft, DemoJournal $journal, PublicContentArticle $articles): Response
    {
        return $this->readSnapshot(function () use ($draft, $journal, $articles): Response {
            $story = $journal->article($draft);
            abort_if($story === null, 404);

            return response()->view('content-studio.demo-article', [
                'story' => $story,
                'publicArticle' => $articles->forDraft(ContentDraft::findOrFail($draft)),
                'events' => $journal->events($story['property']),
                'revision' => $journal->revision($story['property']),
                'updatesUrl' => route('studio.demo.updates', ['property' => $story['property']], absolute: false),
            ]);
        });
    }

    public function updates(Request $request, DemoJournal $journal): JsonResponse
    {
        $input = $request->validate(['property' => 'nullable|uuid']);

        return $this->readSnapshot(fn () => response()->json(['revision' => $journal->revision($input['property'] ?? null)]));
    }

    private function readSnapshot(Closure $reader): Response|JsonResponse
    {
        return DB::connection()->readSnapshot(function () use ($reader): Response|JsonResponse {
            // A background draft may finish during rendering. Content and revision must describe the same state.
            return $reader();
        });
    }
}
