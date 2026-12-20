@props(['title', 'backgroundImage'])

<header class="hero app-shell">
    <img src="{{ $backgroundImage }}" alt="" class="hero__background">
    <div class="hero__overlay" aria-hidden="true"></div>
    <div class="hero__content app-container">
        <h1 class="hero__title">{{ $title }}</h1>
    </div>
</header>
