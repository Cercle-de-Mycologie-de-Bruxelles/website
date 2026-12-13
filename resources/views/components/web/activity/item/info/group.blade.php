@props(['title'])

<div {{ $attributes->class(['info-group']) }}>
    <h5 class="group-title">{{ $title }}</h5>
    <ul class="infos-container">
        {!! $slot !!}
    </ul>
</div>
