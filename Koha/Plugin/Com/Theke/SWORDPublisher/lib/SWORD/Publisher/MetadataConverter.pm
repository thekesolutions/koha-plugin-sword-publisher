package SWORD::Publisher::MetadataConverter;

# Copyright 2026 Theke Solutions
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

use Modern::Perl;

use utf8;

use XML::Writer;

=head1 NAME

SWORD::Publisher::MetadataConverter - MARC to Atom Entry converter

=head1 SYNOPSIS

    my $converter  = SWORD::Publisher::MetadataConverter->new;
    my $atom_entry = $converter->marc_to_atom_entry( $record, $mapping );

=head1 DESCRIPTION

Converts a MARC::Record into an Atom Entry with embedded Dublin Core terms,
driven by a configurable attribute mapping.

The mapping is a hashref where keys are MARC field+subfield specs (e.g. "245a")
and values are DC qualified element names (e.g. "dcterms:title").

=cut

sub new {
    my ($class) = @_;
    return bless {}, $class;
}

=head2 marc_to_atom_entry

    my $xml = $converter->marc_to_atom_entry( $record, $mapping );

=cut

sub marc_to_atom_entry {
    my ( $self, $record, $mapping ) = @_;

    $mapping //= {};

    # Apply default mapping if none provided
    if ( !%{$mapping} ) {
        $mapping = $self->default_mapping;
    }

    my $xml = XML::Writer->new(
        OUTPUT      => 'self',
        DATA_MODE   => 1,
        DATA_INDENT => 2,
    );

    $xml->xmlDecl('UTF-8');
    $xml->startTag(
        'entry',
        'xmlns'         => 'http://www.w3.org/2005/Atom',
        'xmlns:dcterms' => 'http://purl.org/dc/terms/',
    );

    # Extract title for the atom:title element
    my $title = $record->subfield( '245', 'a' ) // 'Untitled';
    $title =~ s/\s*[\/:]$//;

    $xml->dataElement( 'title', $title );

    # atom:id
    my $biblio_id = $record->subfield( '999', 'c' ) // time();
    $xml->dataElement( 'id', "koha:biblio:$biblio_id" );

    # atom:updated
    $xml->dataElement( 'updated', _now_iso8601() );

    # atom:author from 100$a
    my $author = $record->subfield( '100', 'a' );
    if ($author) {
        $author =~ s/[.,:;\s]+$//;
        $xml->startTag('author');
        $xml->dataElement( 'name', $author );
        $xml->endTag('author');
    }

    # atom:summary from 520$a
    my $abstract = $record->subfield( '520', 'a' );
    if ($abstract) {
        $xml->dataElement( 'summary', $abstract, type => 'text' );
    }

    # Emit DC terms from the mapping
    # Seed with title to avoid duplication
    my %seen = ( "dc.title:$title" => 1 );
    for my $spec ( sort keys %{$mapping} ) {
        my $dim_field = $mapping->{$spec};

        my ( $tag, $subfield_code ) = _parse_spec($spec);
        next unless $tag && $subfield_code;

        my @fields = $record->field($tag);
        for my $field (@fields) {
            my @values = $field->subfield($subfield_code);
            for my $value (@values) {
                next unless defined $value && $value =~ /\S/;

                $value =~ s/[.,:;\s]+$//;

                my $key = "$dim_field:$value";
                next if $seen{$key}++;

                $xml->dataElement( 'dcterms:field', $value, dim => $dim_field );
            }
        }
    }

    $xml->endTag('entry');

    return $xml->end();
}

=head2 marc_to_atom_fields

    my $fields = $converter->marc_to_atom_fields( $record, $mapping );

Returns an arrayref of { element, value } hashes for preview display.

=cut

sub marc_to_atom_fields {
    my ( $self, $record, $mapping ) = @_;

    $mapping //= {};
    $mapping = $self->default_mapping if !%{$mapping};

    my @fields;
    my $title = $record->subfield( '245', 'a' ) // 'Untitled';
    $title =~ s/\s*[\/:]$//;
    push @fields, { element => 'title', value => $title };

    my $author = $record->subfield( '100', 'a' );
    if ($author) {
        $author =~ s/[.,:;\s]+$//;
        push @fields, { element => 'author', value => $author };
    }

    my %seen;
    for my $spec ( sort keys %{$mapping} ) {
        my $dc_element = $mapping->{$spec};
        my ( $tag, $subfield_code ) = _parse_spec($spec);
        next unless $tag && $subfield_code;

        for my $field ( $record->field($tag) ) {
            for my $value ( $field->subfield($subfield_code) ) {
                next unless defined $value && $value =~ /\S/;
                $value =~ s/[.,:;\s]+$//;
                my $key = "$dc_element:$value";
                next if $seen{$key}++;
                push @fields, { element => $dc_element, value => $value };
            }
        }
    }

    return \@fields;
}

=head2 default_mapping

Returns a sensible default MARC-to-DC mapping

=cut

sub default_mapping {
    return {
        '245a' => 'dc.title',
        '100a' => 'dc.contributor.author',
        '700a' => 'dc.contributor.other',
        '520a' => 'dc.description.abstract',
        '260b' => 'dc.publisher',
        '260c' => 'dc.date.issued',
        '020a' => 'dc.identifier',
        '022a' => 'dc.identifier',
        '650a' => 'dc.subject',
        '041a' => 'dc.language.iso',
        '300a' => 'dc.format',
        '856u' => 'dc.relation',
    };
}

sub _parse_spec {
    my ($spec) = @_;

    # "245a" => ("245", "a")
    if ( $spec =~ /^(\d{3})(\w)$/ ) {
        return ( $1, $2 );
    }

    return ();
}

sub _now_iso8601 {
    my @t = gmtime;
    return sprintf(
        '%04d-%02d-%02dT%02d:%02d:%02dZ',
        $t[5] + 1900, $t[4] + 1, $t[3], $t[2], $t[1], $t[0]
    );
}

1;
