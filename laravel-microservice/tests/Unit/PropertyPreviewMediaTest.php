<?php

namespace Tests\Unit;

use App\Domain\ContentGeneration\PropertyPreviewMedia;
use Tests\TestCase;

class PropertyPreviewMediaTest extends TestCase
{
    public function test_only_approved_https_property_photos_reach_the_browser(): void
    {
        config(['property_media.allowed_hosts' => ['9bnb.com', 'www.9bnb.com', 'evil.com; script-src *', '127.0.0.1']]);
        $media = new PropertyPreviewMedia;
        $this->assertSame(['9bnb.com', 'www.9bnb.com'], $media->hosts());
        $this->assertNull($media->hero(null));
        foreach (['javascript:alert(1)', 'http://9bnb.com/a.jpg', 'https://9bnb.com.evil.com/a.jpg',
            'https://127.0.0.1/a.jpg', 'https://secret@9bnb.com/a.jpg', 'https://9bnb.com:8443/a.jpg',
            'https://9bnb.com\\@evil.com/a.jpg', "https://9bnb.com/a\nb.jpg", '//9bnb.com/a.jpg'] as $url) {
            $this->assertNull($media->hero([$url]));
        }
        $this->assertSame('https://9bnb.com/a.jpg', $media->hero([['url' => 'https://9bnb.com/a.jpg']]));
        $this->assertSame('https://www.9bnb.com/b.jpg', $media->hero(['https://evil.com/no.jpg', 'https://www.9bnb.com/b.jpg']));
    }
}
