<?php

declare(strict_types=1);

namespace App\View\Composers;

use App\Navigation\NavigationRegistry;
use App\Services\ContextService;
use Illuminate\View\View;
use function App\Helpers\getPageContext;
use function App\Helpers\matchesAnyContext;

/**
 * Class NavigationComposer
 *
 * A view composer that provides navigation links to views.
 */
class NavigationComposer implements Composer
{
    public function __construct(
        protected NavigationRegistry $registry,
        protected ContextService $contextService,
    ) {}

    /**
     * Compose the view with navigation links.
     *
     * @param View $view
     */
    public function compose(View $view): void
    {
        $context = $this->contextService->getPageContext($view);

        $filteredItems = array_filter($this->registry->getItems(), function ($item) use ($context) {
            return $this->contextService->matchesAnyContext($item->context, $context);
        });

        $view->with('navigationLinks', $filteredItems);
    }
}