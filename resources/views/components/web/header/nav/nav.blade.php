@props(['links' => []])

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
        <div class="navbar__menu" aria-label="Menu de navigation">
            <ul class="navbar__links">
                @foreach($links as $link)
                    <li class="navbar__link-wrapper">

                        @php($isCurrent = $link->isCurrentPage())
                        <a href="{{ $link->url() }}"
                                @if($isCurrent)
                                    aria-current="page"
                                @endif
                                @class([
                                   'navbar__link',
                                   'current' => $isCurrent
                                ])>

                            <x-svg-icon :path="$link->icon" class="navbar__link--icon"/>
                            <span class="navbar__link--text">
                                {{ $link->label }}
                            </span>
                            <x-svg-icon :path="'arrow.svg'" class="navbar__link--icon-arrow"/>

                        </a>
                    </li>
                @endforeach
            </ul>
        </div>
    </div>
</nav>