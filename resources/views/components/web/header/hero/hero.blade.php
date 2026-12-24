@props([
    'title',
    'imageUrl',
    'imageAuthor' => '',
    'isCatalog' => false
])

<header @class(["hero", "app-shell", "hero--catalog" => $isCatalog]) id="main-hero">
    @if($imageUrl)
        <figure>
            <img src="{{ $imageUrl }}"
                 alt=""
                 class="hero__background"
                 fetchpriority="high"
            >
            @if($isCatalog)
                <figcaption class="hero__caption">
                    <span class="hero__caption-item hero__caption-item-title">{{ $title }}</span>
                    @if($imageAuthor)
                        <span class="hero__caption-item hero__caption-item-author">Photo&nbsp;: {{ $imageAuthor }}</span>
                    @endif
                </figcaption>
            @endif
        </figure>
    @endif
    @if(!$isCatalog)
        <div class="hero__overlay" aria-hidden="true"></div>
        <div class="hero__content app-container">
            <h1 class="hero__title">{{ $title }}</h1>
        </div>
    @endif
</header>
