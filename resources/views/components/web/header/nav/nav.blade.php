<nav class="navbar">
    <div class="navbar__content app-shell">
        <div class="navbar__bar">
            <x-web.header.nav.logo/>
            <div class="navbar__actions">
                <button class="navbar__toggle-burger" aria-label="Basculer ouverture du menu">
                    <x-svg-icon :path="'burger-menu.svg'" class="burger-icon"/>
                    <x-svg-icon :path="'close.svg'" class="close-icon"/>
                </button>
            </div>
        </div>
        <div class="navbar__menu">
            <ul class="navbar__links">
                @php
                // temporary
                    $links = [
                        ['Accueil', route('home', [], false), 'page-icons/home.svg'],
                        ['Activités', route('activities', [], false), 'calendar.svg'],
                        ['Identifications', '#', 'page-icons/identification.svg'],
                        ['Ressources & Archives', route('publications', [], false), 'page-icons/archives.svg'],
                        ['Relevés', route('excursions', [], false), 'page-icons/inventory.svg']
                    ]
                @endphp
                @foreach($links as $link_info)
                    <li class="navbar__link-wrapper">
                        <a href="{{ $link_info[1] }}"
                               @class([
                                   'navbar__link',
                                   'current' => $loop->first
                                ])>
                            <x-svg-icon :path="$link_info[2]" class="navbar__link--icon"/>
                            <span class="navbar__link--text">
                                {{ $link_info[0] }}
                            </span>
                            <x-svg-icon :path="'arrow.svg'" class="navbar__link--icon-arrow"/>
                        </a>
                    </li>
                @endforeach
            </ul>
        </div>
    </div>
</nav>