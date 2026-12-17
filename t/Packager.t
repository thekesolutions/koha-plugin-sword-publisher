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

use Test::More tests => 4;
use Test::NoWarnings;

use Archive::Zip qw( :ERROR_CODES );
use Encode       qw( encode );
use File::Temp;
use Mojo::Asset::Memory;
use Mojo::Headers;
use Mojo::Upload;
use XML::LibXML;

use SWORD::Publisher::Packager;

subtest '_build_mets() tests' => sub {

    plan tests => 6;

    my $atom_entry = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <title>Informe de gestión</title>
  <author><name>Banco Central</name></author>
  <dcterms:field dim="dc.title" language="es">Informe de gestión</dcterms:field>
  <dcterms:field dim="dc.contributor.author">Banco Central</dcterms:field>
  <dcterms:field dim="dc.format.extent" language="es">12 p.</dcterms:field>
  <dcterms:field dim="dc.date.issued">2026</dcterms:field>
</entry>
XML

    my $upload = Mojo::Upload->new(
        asset    => Mojo::Asset::Memory->new->add_chunk('%PDF-1.4 fake'),
        filename => 'informe.pdf',
        headers  => Mojo::Headers->new->content_type('application/pdf'),
    );

    my $packager = SWORD::Publisher::Packager->for_iri('http://purl.org/net/sword/package/METSDSpaceSIP');
    my $doc      = XML::LibXML->load_xml( string => $packager->_build_mets( [$upload], $atom_entry ) );
    my $xpc      = XML::LibXML::XPathContext->new($doc);
    $xpc->registerNs( 'mets',  'http://www.loc.gov/METS/' );
    $xpc->registerNs( 'dim',   'http://www.dspace.org/xmlns/dspace/dim' );
    $xpc->registerNs( 'xlink', 'http://www.w3.org/1999/xlink' );

    is(
        $xpc->findvalue('//dim:field[@element="format"][@qualifier="extent"]/@lang'), 'es',
        'language of a dcterms field is kept as the DIM lang attribute'
    );
    is(
        $xpc->findnodes('//dim:field[@element="date"][@qualifier="issued"]/@lang')->size, 0,
        'no lang attribute when the dcterms field has no language'
    );
    is( $xpc->findnodes('//dim:field[@element="title"]')->size, 1, 'title is emitted once' );
    is(
        $xpc->findnodes('//dim:field[@element="contributor"][@qualifier="author"]')->size, 1,
        'author is emitted once'
    );
    is(
        $xpc->findvalue('//mets:file/mets:FLocat/@xlink:href'), 'informe.pdf',
        'file is listed in the fileSec'
    );
    is( $xpc->findvalue('//mets:file/@MIMETYPE'), 'application/pdf', 'file MIME type is kept' );
};

subtest '_emit_dim_fields() tests' => sub {

    plan tests => 4;

    my $packager = SWORD::Publisher::Packager->for_iri('http://purl.org/net/sword/package/METSDSpaceSIP');

    my $abstracts = sub {
        my ($atom_entry) = @_;
        my $doc          = XML::LibXML->load_xml( string => $packager->_build_mets( [], $atom_entry ) );
        my $xpc          = XML::LibXML::XPathContext->new($doc);
        $xpc->registerNs( 'dim', 'http://www.dspace.org/xmlns/dspace/dim' );
        return [ map { $_->textContent }
                $xpc->findnodes('//dim:field[@element="description"][@qualifier="abstract"]') ];
    };

    is_deeply(
        $abstracts->(<<'XML'),
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <title>T</title>
  <dcterms:field dim="dc.description.abstract">Only in dcterms</dcterms:field>
</entry>
XML
        ['Only in dcterms'],
        'dcterms abstract is kept when the entry has no atom:summary'
    );

    is_deeply(
        $abstracts->(<<'XML'),
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <title>T</title>
  <summary type="text">Síntesis</summary>
  <dcterms:field dim="dc.description.abstract">Síntesis</dcterms:field>
</entry>
XML
        ['Síntesis'],
        'atom:summary wins and the dcterms abstract is not duplicated'
    );

    my $titles = sub {
        my ($atom_entry) = @_;
        my $doc          = XML::LibXML->load_xml( string => $packager->_build_mets( [], $atom_entry ) );
        my $xpc          = XML::LibXML::XPathContext->new($doc);
        $xpc->registerNs( 'dim', 'http://www.dspace.org/xmlns/dspace/dim' );
        return [ map { $_->textContent } $xpc->findnodes('//dim:field[@element="title"][not(@qualifier)]') ];
    };

    is_deeply(
        $titles->(<<'XML'),
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <title>Atom title</title>
  <dcterms:field dim="dc.title" language="es">Mapped title</dcterms:field>
</entry>
XML
        ['Atom title'],
        'atom:title wins over a dcterms dc.title'
    );

    is_deeply(
        $titles->(<<'XML'),
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:dcterms="http://purl.org/dc/terms/">
  <dcterms:field dim="dc.title">Mapped title</dcterms:field>
</entry>
XML
        ['Mapped title'],
        'dcterms dc.title is kept when the entry has no atom:title'
    );
};

subtest 'build_zip() tests' => sub {

    plan tests => 6;

    my $filename = 'informe-gestión-2026.pdf';
    my $upload   = Mojo::Upload->new(
        asset    => Mojo::Asset::Memory->new->add_chunk('%PDF-1.4 fake'),
        filename => $filename,
        headers  => Mojo::Headers->new->content_type('application/pdf'),
    );

    my $packager = SWORD::Publisher::Packager->for_iri('http://purl.org/net/sword/package/METSDSpaceSIP');
    my $bytes    = $packager->build_zip(
        [$upload],
        '<entry xmlns="http://www.w3.org/2005/Atom"><title>Informe de gestión</title></entry>'
    );

    ok( index( $bytes, encode( 'UTF-8', $filename ) ) >= 0, 'non-ASCII entry name is stored as UTF-8' );
    ok( index( $bytes, "gesti\xF3n" ) < 0,                  'entry name is not stored as Latin-1' );

    my $tmp = File::Temp->new( SUFFIX => '.zip' );
    binmode $tmp;
    print {$tmp} $bytes;
    close $tmp;

    my $zip = Archive::Zip->new;
    is( $zip->read( $tmp->filename ), AZ_OK, 'package is a valid zip' );

    my ($member) = grep { $_->fileName ne 'mets.xml' } $zip->members;
    is( $member->fileName, $filename, 'entry name reads back as the original filename' );
    ok( $member->{bitFlag} & 0x0800, 'entry has the UTF-8 (EFS) flag set' );
    is( $zip->contents($member), '%PDF-1.4 fake', 'entry content is the file content' );
};
