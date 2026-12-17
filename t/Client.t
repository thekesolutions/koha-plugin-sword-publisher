#!/usr/bin/env perl

# This file is part of koha-plugin-sword-publisher
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses>.

use Modern::Perl;
use utf8;

use Test::More tests => 2;
use Test::NoWarnings;
use Test::Exception;

use Archive::Zip qw( :ERROR_CODES );
use Digest::MD5  qw( md5_hex );
use Encode       qw( encode );
use File::Temp;
use Mojo::Asset::Memory;
use Mojo::Headers;
use Mojo::Upload;
use Mojo::IOLoop::Server;
use Mojo::Util;
use Mojolicious;
use XML::LibXML;

use SWORD::Publisher::Client;

my $atom_entry = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <title>Informe de gestión</title>
  <id>koha:biblio:1</id>
  <dcterms:field dim="dc.date.issued">2026</dcterms:field>
</entry>
XML

my $receipt_xml = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:sword="http://purl.org/net/sword/terms/">
  <title>Informe de gestion</title>
  <link rel="alternate" href="https://repo.example.org/handle/123/456"/>
  <sword:treatment>Item submitted to workflow</sword:treatment>
</entry>
XML

my $error_xml = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<sword:error xmlns="http://www.w3.org/2005/Atom" xmlns:sword="http://purl.org/net/sword/terms/">
  <title>ERROR</title>
  <summary>This server does not support RFC2387 Multipart uploads, to be removed in SWORD v2.1</summary>
</sword:error>
XML

# Fake SWORD server: records the requests it gets and answers with whatever
# $response holds
my @requests;
my $response;

my $app = Mojolicious->new;
$app->log->level('fatal');
$app->routes->post('/collection/1')->to(
    cb => sub {
        my $c = shift;
        push @requests,
            {
            method  => $c->req->method,
            headers => $c->req->headers->clone,
            body    => $c->req->body,
            };
        $c->res->headers->location( $response->{location} ) if $response->{location};
        $c->res->headers->content_type( $response->{content_type} // 'application/atom+xml' );
        $c->render( data => $response->{body}, status => $response->{status} );
    }
);

sub new_client {
    my $client = SWORD::Publisher::Client->new( username => 'user', password => 'pass' );
    $client->ua->server->app($app);
    return $client;
}

sub new_upload {
    my ( $filename, $content, $type ) = @_;
    return Mojo::Upload->new(
        asset    => Mojo::Asset::Memory->new->add_chunk($content),
        filename => $filename,
        headers  => Mojo::Headers->new->content_type($type),
    );
}

subtest 'deposit() tests' => sub {

    plan tests => 6;

    subtest 'deposit with files is a binary deposit of the package' => sub {

        plan tests => 17;

        @requests = ();
        $response = {
            status   => 201,
            body     => $receipt_xml,
            location => 'https://repo.example.org/swordv2/edit/abc',
        };

        my $receipt = new_client()->deposit(
            collection_iri => '/collection/1',
            atom_entry     => $atom_entry,
            files          => [ new_upload( 'informe.pdf', '%PDF-1.4 fake', 'application/pdf' ) ],
            packaging      => 'http://purl.org/net/sword/package/METSDSpaceSIP',
        );

        is( scalar @requests, 1, 'A single request is sent' );

        my $req     = $requests[0];
        my $headers = $req->{headers};

        is( $req->{method},         'POST',            'POST to the collection IRI' );
        is( $headers->content_type, 'application/zip', 'Body is sent as application/zip, not multipart' );
        is(
            $headers->header('Content-Disposition'), 'attachment; filename=deposit.zip',
            'Content-Disposition carries the package filename'
        );
        is(
            $headers->header('Packaging'), 'http://purl.org/net/sword/package/METSDSpaceSIP',
            'Packaging header is set'
        );
        is( $headers->header('In-Progress'), 'false', 'In-Progress is false' );
        is(
            $headers->authorization, 'Basic ' . Mojo::Util::b64_encode( 'user:pass', '' ),
            'Basic auth is sent'
        );

        my $body = $req->{body};
        is( $headers->header('Content-MD5'), md5_hex($body), 'Content-MD5 matches the body' );
        unlike( $body, qr/^--SWORDPublisher/, 'No multipart boundary in the body' );

        my $tmp = File::Temp->new( SUFFIX => '.zip' );
        binmode $tmp;
        print {$tmp} $body;
        close $tmp;

        my $zip = Archive::Zip->new;
        is( $zip->read( $tmp->filename ), AZ_OK, 'Body is a valid zip' );
        is_deeply( [ sort $zip->memberNames ], [ 'informe.pdf', 'mets.xml' ], 'Package holds the file and mets.xml' );
        is( $zip->contents('informe.pdf'), '%PDF-1.4 fake', 'File content is packaged as-is' );

        my $mets =
            XML::LibXML::XPathContext->new( XML::LibXML->load_xml( string => scalar $zip->contents('mets.xml') ) );
        $mets->registerNs( 'dim', 'http://www.dspace.org/xmlns/dspace/dim' );
        is(
            $mets->findvalue('//dim:field[@mdschema="dc"][@element="title"]'), 'Informe de gestión',
            'mets.xml carries the title from the Atom entry'
        );
        is(
            $mets->findvalue('//dim:field[@mdschema="dc"][@element="date"][@qualifier="issued"]'), '2026',
            'mets.xml carries the mapped dcterms fields'
        );

        is( $receipt->{status},        201,                                         'Receipt status' );
        is( $receipt->{location},      'https://repo.example.org/swordv2/edit/abc', 'Receipt location' );
        is( $receipt->{alternate_url}, 'https://repo.example.org/handle/123/456',   'Receipt alternate URL' );
    };

    subtest 'deposit without files is a metadata-only deposit' => sub {

        plan tests => 4;

        @requests = ();
        $response = { status => 201, body => $receipt_xml };

        my $receipt = new_client()->deposit(
            collection_iri => '/collection/1',
            atom_entry     => $atom_entry,
        );

        is( scalar @requests, 1, 'A single request is sent' );
        is(
            $requests[0]->{headers}->content_type, 'application/atom+xml;type=entry',
            'Body is sent as an Atom entry'
        );
        is( $requests[0]->{body},  encode( 'UTF-8', $atom_entry ), 'Atom entry is sent UTF-8 encoded' );
        is( $receipt->{treatment}, 'Item submitted to workflow',   'Receipt treatment' );
    };

    subtest 'rejected deposit throws DepositFailed with the server error' => sub {

        plan tests => 5;

        $response = { status => 405, body => $error_xml };

        throws_ok {
            new_client()->deposit(
                collection_iri => '/collection/1',
                atom_entry     => $atom_entry,
                files          => [ new_upload( 'informe.pdf', '%PDF-1.4 fake', 'application/pdf' ) ],
            );
        }
        'SWORD::Publisher::Exception::DepositFailed', 'Exception thrown';

        my $e = $@;
        is( $e->status, 405, 'status is the HTTP code' );
        is(
            $e->details, 'This server does not support RFC2387 Multipart uploads, to be removed in SWORD v2.1',
            'details is the atom:summary of the SWORD error document'
        );
        like( $e->url, qr{/collection/1$}, 'url is the collection IRI' );
        like(
            $e->message, qr{^SWORD deposit failed: HTTP 405 - This server does not support},
            'message keeps the format used in the logs'
        );
    };

    subtest 'Spring Boot JSON errors are reported by their message' => sub {

        plan tests => 2;

        $response = {
            status       => 500,
            content_type => 'application/json',
            body         => '{"status":500,"message":"Invalid metadata field dc.foo"}',
        };

        throws_ok {
            new_client()->deposit( collection_iri => '/collection/1', atom_entry => $atom_entry );
        }
        'SWORD::Publisher::Exception::DepositFailed', 'Exception thrown';

        is( $@->details, 'Invalid metadata field dc.foo', 'details is the JSON message' );
    };

    subtest 'unreachable server throws DepositFailed without a status' => sub {

        plan tests => 3;

        my $client = SWORD::Publisher::Client->new( username => 'user', password => 'pass' );
        $client->ua->connect_timeout(2);

        # Grab a free port and close it again, so nothing listens on it
        my $port = Mojo::IOLoop::Server->generate_port;

        throws_ok {
            $client->deposit( collection_iri => "http://127.0.0.1:$port/collection/1", atom_entry => $atom_entry );
        }
        'SWORD::Publisher::Exception::DepositFailed', 'Exception thrown';

        is( $@->status, undef, 'No HTTP status' );
        like( $@->message, qr{^SWORD deposit failed: .+ \(URL: http://127\.0\.0\.1:$port/collection/1\)$}, 'message' );
    };

    subtest 'unsupported packaging is not sent' => sub {

        plan tests => 2;

        @requests = ();

        throws_ok {
            new_client()->deposit(
                collection_iri => '/collection/1',
                atom_entry     => $atom_entry,
                files          => [ new_upload( 'informe.pdf', '%PDF-1.4 fake', 'application/pdf' ) ],
                packaging      => 'http://purl.org/net/sword/package/SimpleZip',
            );
        }
        qr/Unsupported packaging format/, 'Dies on an unknown packaging';

        is( scalar @requests, 0, 'Nothing was sent' );
    };
};
