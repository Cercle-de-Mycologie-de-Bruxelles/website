@props(['simplified' => false])

@php
    // temporary
    $directory = public_path('images/hero/home');
    $extensions = ['jpg', 'jpeg', 'png', 'gif'];

    $files = File::exists($directory)
        ? collect(File::files($directory))->filter(
            fn ($file) => in_array(strtolower($file->getExtension()), $extensions, true)
        )
        : collect();

    $randomImage = $files->isNotEmpty()
        ? 'images/hero/home/' . $files->random()->getFilename()
        : null;
@endphp

@if(!$simplified)
    <x-web.header.hero
            :title="'Activités 2026'"
            :background-image="asset($randomImage)"
    />
@endif
<x-web.header.nav :links="$navigationLinks" :simplified="$simplified"/>
