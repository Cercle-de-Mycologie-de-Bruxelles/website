<?php

namespace App\Http\Controllers;

use App\Header\Catalog;
use App\Models\Activity;
use App\Services\HeaderImageDeckService;
use Illuminate\Http\Request;
use Illuminate\View\View;

/**
 * Class HomeController
 *
 * Controller responsible for handling requests to the home page.
 */
class HomeController extends Controller{

    public function __construct(
        public HeaderImageDeckService $deckService,
    )
    {}

    /**
     * Display the home page with the next activity and hero image.
     * @param Request $request
     * @return View
     */
	public function display(Request $request): View
    {
        $nextActivity = $this->getNextActivity();
        $hero = $this->getHeroImage($request);

		return view('web.home.home', ['nextActivity' => $nextActivity, 'hero' => $hero]);
	}

    /**
     * Get the next upcoming activity if it is within the featured duration.
     * @return Activity|null
     */
    private function getNextActivity() : ?Activity
    {
        $nextActivity = Activity::getNextUpcomingActivity();

        $featuredDuration = config('cmb.activity_featured_duration_days');

        if ($nextActivity && $nextActivity->fullDaysUntilStart() > $featuredDuration) {
            return null; // don't display next
        }

        return $nextActivity;
    }

    /**
     * Get the next hero image.
     * @param Request $request
     * @return array the hero image data including 'url', 'title', and 'author'.
     */
    private function getHeroImage(Request $request): array
    {
        return $this->deckService->nextItem(
            $request->session(),
            'home_header.remaining_images',
            Catalog::fromConfig('headers.home.catalog')->items(),
        );
    }
}
