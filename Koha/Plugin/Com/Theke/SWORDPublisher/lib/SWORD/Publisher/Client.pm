package SWORD::Publisher::Client;

# Copyright 2026 Theke Solutions
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

use Modern::Perl;

use Encode;
use Mojo::UserAgent;
use Mojo::Util qw(b64_encode);
use XML::LibXML;
use Digest::MD5;

use SWORD::Publisher::Exceptions;
use SWORD::Publisher::Packager;
use XML::Writer;

use base qw(Class::Accessor);

__PACKAGE__->mk_accessors(qw(username password ua));

=head1 NAME

SWORD::Publisher::Client - SWORDv2 protocol client

=head1 SYNOPSIS

    my $client = SWORD::Publisher::Client->new(
        username => 'user',
        password => 'pass',
    );

    my $collections = $client->get_service_document($url);
    my $receipt     = $client->deposit( %params );

=cut

sub new {
    my ( $class, %args ) = @_;

    my $self = $class->SUPER::new( \%args );
    $self->ua( Mojo::UserAgent->new );

    return $self;
}

=head2 get_service_document

    my $collections = $client->get_service_document($service_document_url);

Fetches and parses a SWORDv2 service document. Returns an arrayref of
workspaces, each containing collections with their properties.

=cut

sub get_service_document {
    my ( $self, $url ) = @_;

    my $tx = $self->ua->get(
        $url => {
            Authorization => $self->_auth_header,
        }
    );

    die "HTTP error fetching service document: " . $tx->result->code
        unless $tx->result->is_success;

    my $doc = XML::LibXML->load_xml( string => $tx->result->body );

    my $xpc = XML::LibXML::XPathContext->new($doc);
    $xpc->registerNs( 'app',     'http://www.w3.org/2007/app' );
    $xpc->registerNs( 'atom',    'http://www.w3.org/2005/Atom' );
    $xpc->registerNs( 'sword',   'http://purl.org/net/sword/terms/' );
    $xpc->registerNs( 'dcterms', 'http://purl.org/dc/terms/' );

    my @workspaces;

    for my $ws_node ( $xpc->findnodes('//app:workspace') ) {
        my $ws_title = $xpc->findvalue( 'atom:title', $ws_node ) // 'Untitled';

        my @collections;
        for my $col_node ( $xpc->findnodes( 'app:collection', $ws_node ) ) {
            my $col_href  = $col_node->getAttribute('href');
            my $col_title = $xpc->findvalue( 'atom:title',       $col_node ) // 'Untitled';
            my $abstract  = $xpc->findvalue( 'dcterms:abstract', $col_node ) // '';

            my @accept_packaging =
                map { $_->textContent } $xpc->findnodes( 'sword:acceptPackaging', $col_node );

            # Nested service documents (sub-communities in DSpace)
            my @sub_services =
                map { $_->textContent } $xpc->findnodes( 'sword:service', $col_node );

            push @collections,
                {
                href             => $col_href,
                title            => $col_title,
                abstract         => $abstract,
                accept_packaging => \@accept_packaging,
                sub_services     => \@sub_services,
                };
        }

        push @workspaces,
            {
            title       => $ws_title,
            collections => \@collections,
            };
    }

    return \@workspaces;
}

=head2 deposit

    my $receipt = $client->deposit(
        collection_iri => $col_iri,
        atom_entry     => $atom_xml,
        files          => \@mojo_uploads,
        packaging      => $packaging_iri,
    );

Performs a SWORDv2 deposit. If files are provided, packages them (together
with the metadata from the Atom entry) using the appropriate Packager subclass
and does a binary deposit of the package. Otherwise deposits metadata only.

RFC2387 multipart deposits are not used: they were dropped from the SWORDv2
server library DSpace relies on since 8.0 (io.gdcc:sword2-server 2.0.0), which
answers them with 405. Binary deposits are supported by every DSpace version.

Returns a hashref with deposit receipt info. Throws
L<SWORD::Publisher::Exception::DepositFailed> if the server cannot be reached or
does not accept the deposit.

=cut

sub deposit {
    my ( $self, %args ) = @_;

    my $col_iri    = $args{collection_iri};
    my $atom_entry = $args{atom_entry};
    my $files      = $args{files}     // [];
    my $packaging  = $args{packaging} // 'http://purl.org/net/sword/package/METSDSpaceSIP';

    if ( @{$files} ) {
        return $self->_binary_deposit( $col_iri, $atom_entry, $files, $packaging );
    } else {
        return $self->_metadata_only_deposit( $col_iri, $atom_entry );
    }
}

sub _binary_deposit {
    my ( $self, $col_iri, $atom_entry, $files, $packaging ) = @_;

    my $packager    = SWORD::Publisher::Packager->for_iri($packaging);
    my $zip_content = $packager->build_zip( $files, $atom_entry );

    my $tx = $self->ua->post(
        $col_iri => {
            Authorization         => $self->_auth_header,
            'Content-Type'        => 'application/zip',
            'Content-Disposition' => 'attachment; filename=deposit.zip',
            'Content-MD5'         => Digest::MD5::md5_hex($zip_content),
            'Packaging'           => $packaging,
            'In-Progress'         => 'false',
        } => $zip_content
    );

    return $self->_parse_receipt($tx);
}

sub _metadata_only_deposit {
    my ( $self, $col_iri, $atom_entry ) = @_;

    my $tx = $self->ua->post(
        $col_iri => {
            Authorization  => $self->_auth_header,
            'Content-Type' => 'application/atom+xml;type=entry',
            'In-Progress'  => 'false',
        } => Encode::encode( 'UTF-8', $atom_entry )
    );

    return $self->_parse_receipt($tx);
}

sub _parse_receipt {
    my ( $self, $tx ) = @_;

    my $res = eval { $tx->result };
    unless ($res) {
        my $error = $@ || 'unknown error';
        $error =~ s/\s+at \S+ line \d+\.?\s*$//;
        SWORD::Publisher::Exception::DepositFailed->throw(
            message => sprintf( "SWORD deposit failed: %s (URL: %s)", $error, $tx->req->url ),
            url     => $tx->req->url->to_string,
            details => $error,
        );
    }

    unless ( $res->is_success ) {
        my $body    = $res->body // '';
        my $details = $body;

        # Try to extract meaningful info from SWORD error XML
        eval {
            if ( $body =~ /<sword:error/s || $body =~ /<error\s/s ) {
                my $doc = XML::LibXML->load_xml( string => $body );
                my $xpc = XML::LibXML::XPathContext->new($doc);
                $xpc->registerNs( 'sword', 'http://purl.org/net/sword/terms/' );
                $xpc->registerNs( 'atom',  'http://www.w3.org/2005/Atom' );
                my $summary = $xpc->findvalue('//atom:summary') // '';
                $details = $summary if $summary =~ /\S/;
            }
            elsif ( $body =~ /\{/ ) {
                # Spring Boot JSON error — extract message field
                require Mojo::JSON;
                my $json = Mojo::JSON::decode_json($body);
                $details = $json->{message} if $json->{message};
            }
        };

        SWORD::Publisher::Exception::DepositFailed->throw(
            message => sprintf( "SWORD deposit failed: HTTP %s - %s (URL: %s)", $res->code, $details, $tx->req->url ),
            status  => $res->code,
            url     => $tx->req->url->to_string,
            details => $details,
        );
    }

    my $receipt = {
        status   => $res->code,
        location => $res->headers->location // '',
    };

    # Try to parse the deposit receipt XML
    if ( $res->body && $res->headers->content_type =~ /xml/ ) {
        eval {
            my $doc = XML::LibXML->load_xml( string => $res->body );
            my $xpc = XML::LibXML::XPathContext->new($doc);
            $xpc->registerNs( 'atom',  'http://www.w3.org/2005/Atom' );
            $xpc->registerNs( 'sword', 'http://purl.org/net/sword/terms/' );

            $receipt->{title}     = $xpc->findvalue('//atom:title')      // '';
            $receipt->{treatment} = $xpc->findvalue('//sword:treatment') // '';

            my $alt = $xpc->findvalue('//atom:link[@rel="alternate"]/@href');
            $receipt->{alternate_url} = $alt if $alt;
        };
    }

    return $receipt;
}

=head2 get_community_tree

    my $tree = $client->get_community_tree($base_url);

Fetches the DSpace 7+ REST API community/collection hierarchy and returns
a tree structure. C<$base_url> is the DSpace server base URL (derived from
the service document URL by stripping C</server/swordv2/servicedocument>).

Each node has: name, type (community|collection), children, and for
collections: href (the SWORD collection IRI).

=cut

sub get_community_tree {
    my ( $self, $base_url ) = @_;

    my $api = "$base_url/server/api/core";

    my $top = $self->_dspace_api_get("$api/communities/search/top?size=200");
    my @tree;

    for my $comm ( @{ $top->{_embedded}{communities} // [] } ) {
        push @tree, $self->_build_community_node( $api, $comm );
    }

    return \@tree;
}

sub _build_community_node {
    my ( $self, $api, $comm ) = @_;

    my $cid  = $comm->{id};
    my @children;

    # Sub-communities
    my $subs = $self->_dspace_api_get("$api/communities/$cid/subcommunities?size=200");
    for my $sc ( @{ $subs->{_embedded}{subcommunities} // [] } ) {
        push @children, $self->_build_community_node( $api, $sc );
    }

    # Collections
    my $cols = $self->_dspace_api_get("$api/communities/$cid/collections?size=200");
    for my $col ( @{ $cols->{_embedded}{collections} // [] } ) {
        push @children, {
            name => $col->{name},
            type => 'collection',
            id   => $col->{id},
        };
    }

    return {
        name     => $comm->{name},
        type     => 'community',
        children => \@children,
    };
}

sub _dspace_api_get {
    my ( $self, $url ) = @_;

    my $tx = $self->ua->get( $url => { Accept => 'application/json' } );

    die "DSpace API error fetching $url: " . $tx->result->code
        unless $tx->result->is_success;

    return $tx->result->json;
}

sub _auth_header {
    my ($self) = @_;

    return 'Basic ' . b64_encode( $self->username . ':' . $self->password, '' );
}

1;
