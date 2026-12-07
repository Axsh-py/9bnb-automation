<div class="demo-artwork demo-tone-{{ crc32($story['city']) % 4 }}" aria-label="{{ $story['image'] ? $story['property_title'].' photograph' : $story['city'].' destination illustration' }}">
    @if($story['image'])
        <img src="{{ $story['image'] }}" alt="{{ $story['property_title'] }}" loading="{{ ($featured ?? false) ? 'eager' : 'lazy' }}" decoding="async" class="demo-property-image">
    @endif
    <div class="demo-artwork-type" @if($story['image']) hidden @endif>
        @include('content-studio.demo-illustration')
        <span class="demo-artwork-country">THE MEXICO EDITION</span>
        <div class="demo-artwork-label"><span class="demo-artwork-city">{{ $story['city'] }}</span><span class="demo-artwork-caption">Destination illustration <span aria-hidden="true">↗</span></span></div>
    </div>
</div>
