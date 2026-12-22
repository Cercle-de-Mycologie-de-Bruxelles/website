<?php

declare(strict_types=1);

namespace App\Providers;

use App\Enums\PageContext;
use App\Navigation\NavigationRegistry;
use App\Navigation\NavigationItem;
use App\View\Composers\NavigationComposer;
use Illuminate\Support\Facades\View;
use Illuminate\Support\ServiceProvider;

class NavigationServiceProvider extends ServiceProvider
{
    /**
     * Register services.
     */
    public function register(): void
    {
        $this->app->singleton(NavigationRegistry::class);

        View::composer([
            'components.web.header.header',
            'components.web.footer.footer',
            'errors.error-layout',
        ], NavigationComposer::class);
    }

    /**
     * Bootstrap services.
     */
    public function boot(NavigationRegistry $registry): void
    {
        $registry
            ->register(
                new NavigationItem(
                    label: 'Accueil',
                    route: 'home',
                    icon: 'page-icons/home.svg',
                    context: [PageContext::DEFAULT, PageContext::ERROR],
                )
            )
            ->register(
                new NavigationItem(
                    label: 'Activités',
                    route: 'activities',
                    icon: 'calendar.svg',
                    context: [PageContext::DEFAULT, PageContext::ERROR],
                )
            )
//            ->register(
//                new NavItem(
//                    label: 'Identifications',
//                    route: 'identifications',
//                    icon: 'page-icons/identification.svg',
//                    context: [PageContext::DEFAULT, PageContext::ERROR],
//                )
//            )
            ->register(
                new NavigationItem(
                    label: 'Ressources & Archives',
                    route: 'publications',
                    icon: 'page-icons/archives.svg',
                    context: [PageContext::DEFAULT],
                )
            )
//            ->register(
//                new NavItem(
//                    label: 'Publications',
//                    route: 'publications',
//                    context: [PageContext::ERROR],
//                )
//            )
            ->register(
                new NavigationItem(
                    label: 'Relevés',
                    route: 'excursions',
                    icon: 'page-icons/inventory.svg',
                    context: [PageContext::DEFAULT, PageContext::ERROR],
                )
            )
            ->register(
                new NavigationItem(
                    label: 'Les champignons parasites des plantes',
                    route: 'parasites',
                    context: [PageContext::ERROR],
                )
            );
    }
}
