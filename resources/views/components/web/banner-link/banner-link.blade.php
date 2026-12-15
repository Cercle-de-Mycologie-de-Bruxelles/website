@props(['grip', 'title', 'link', 'image' => null, 'imageAlt' => ''])

<a {{ $attributes->class(['banner-link']) }} href="{{ $link }}">
    @if($image)
        <div class="illustration-container">
            <img
                class="banner-link__illustration"
                src="{{ $image }}"
                alt="{{ $imageAlt }}"
                draggable="false"
                loading="lazy"
            >
        </div>
    @endif
    <div class="content-container">
        <div class="text-container">
            <p class="grip">{{ $grip }}</p>
            <p class="title">{{ $title }}</p>
        </div>
        <x-svg-icon :path="'arrow.svg'"/>
    </div>
</a>